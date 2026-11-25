import { supabase } from "@/lib/supabase";
import { newId, type AIInsightResult, type Play } from "@/lib/types";

// Mirrors the iPhone app's AI pipeline: private clip upload, a job row, a fire-and-forget
// call to the ai-insights Edge Function, then polling. Clips over 18MB go as sampled frames.

const MAX_INLINE_BYTES = 18 * 1024 * 1024;
const MAX_FRAMES = 30;
const POLL_TIMEOUT_MS = 4 * 60 * 1000;

export interface AIStep {
  (step: string): void;
}

export interface ProbeResult {
  duration: number;
  width: number;
  height: number;
}

/** Reads duration and dimensions from the video file's metadata. */
export function probeVideo(file: Blob): Promise<ProbeResult> {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const video = document.createElement("video");
    video.preload = "metadata";
    const cleanup = () => URL.revokeObjectURL(url);
    video.onloadedmetadata = () => {
      resolve({
        duration: Math.max(video.duration || 0, 0),
        width: video.videoWidth,
        height: video.videoHeight,
      });
    };
    video.onerror = () => {
      cleanup();
      reject(new Error("This file could not be read as a video."));
    };
    video.onloadeddata = cleanup;
    video.src = url;
  });
}

interface SampledFrame {
  second: number;
  jpeg: string;
}

/** Draws evenly spaced frames to a canvas at ~768px wide, like AIFrameSampler on iOS. */
export async function sampleFrames(file: Blob, duration: number): Promise<SampledFrame[]> {
  const url = URL.createObjectURL(file);
  const video = document.createElement("video");
  video.src = url;
  video.muted = true;
  video.preload = "auto";

  try {
    await new Promise<void>((resolve, reject) => {
      video.onloadeddata = () => resolve();
      video.onerror = () => reject(new Error("Could not decode video for frame sampling."));
    });

    const count = Math.min(MAX_FRAMES, Math.max(1, Math.floor(duration)));
    const gap = duration / count;
    const canvas = document.createElement("canvas");
    const scale = 768 / Math.max(video.videoWidth, 1);
    canvas.width = 768;
    canvas.height = Math.round(video.videoHeight * scale);
    const ctx = canvas.getContext("2d");
    if (!ctx) throw new Error("Canvas unavailable");

    const frames: SampledFrame[] = [];
    for (let i = 0; i < count; i++) {
      const t = Math.min(gap * i + gap / 2, Math.max(duration - 0.05, 0));
      await new Promise<void>((resolve) => {
        const onSeek = () => {
          video.removeEventListener("seeked", onSeek);
          resolve();
        };
        video.addEventListener("seeked", onSeek);
        video.currentTime = t;
      });
      ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
      frames.push({
        second: Math.round(t),
        jpeg: canvas.toDataURL("image/jpeg", 0.72).split(",")[1] ?? "",
      });
    }
    return frames;
  } finally {
    URL.revokeObjectURL(url);
  }
}

export interface AIRunResult {
  aiInsights: AIInsightResult;
  aiScore: number;
}

/**
 * Runs one AI insight job for the play. The clip is uploaded first, a job row is inserted under
 * RLS, the Edge Function is called without holding the request open, and the job row is polled.
 */
export async function runAIInsights(args: {
  userID: string;
  play: Play;
  file: Blob;
  mime: string;
  onStep: AIStep;
}): Promise<AIRunResult> {
  const { userID, play, file, mime, onStep } = args;
  const ext = mime.includes("webm") ? "webm" : "mp4";
  const storagePath = `${userID}/ai-${play.id}.${ext}`;

  onStep("Uploading clip");
  const { error: uploadError } = await supabase.storage.from("clips").upload(storagePath, file, {
    contentType: mime,
    upsert: true,
  });
  if (uploadError) throw new Error("The clip could not be uploaded. Check your connection and try again.");

  const { data: signed, error: signError } = await supabase.storage.from("clips").createSignedUrl(storagePath, 3600);
  if (signError || !signed) throw new Error("The clip link could not be created.");

  const jobID = newId();
  const { error: jobError } = await supabase.from("ai_insight_jobs").insert({
    id: jobID,
    user_id: userID,
    play_id: play.id,
    status: "queued",
  });
  if (jobError) throw new Error("The analysis could not be started. Sign in and try again.");

  // Oversized clips: ordered sampled frames instead of inline video.
  const body: Record<string, unknown> = {
    job_id: jobID,
    play_id: play.id,
    video_url: signed.signedUrl,
    metrics: {
      position: play.position,
      duration_s: play.duration.toFixed(2),
      telemetry_score: play.metrics.score,
    },
    context: { client: "web" },
  };
  if (file.size > MAX_INLINE_BYTES) {
    onStep("Sampling frames");
    const frames = await sampleFrames(file, Math.min(play.duration, 60));
    body.frames = frames.map((f) => ({ second: f.second, jpeg_b64: f.jpeg }));
  }

  // Fire and forget: the function writes status/result/error back to the job row.
  void supabase.functions
    .invoke("ai-insights", { body })
    .catch(() => {}); // The job row is the source of truth.

  onStep("Reading the play");
  const started = Date.now();
  let lastStatus = "queued";
  while (Date.now() - started < POLL_TIMEOUT_MS) {
    await new Promise((r) => setTimeout(r, 2000));
    const { data: row, error } = await supabase
      .from("ai_insight_jobs")
      .select("status, result, error")
      .eq("id", jobID)
      .single();
    if (error) continue;
    if (row.status !== lastStatus) {
      lastStatus = row.status;
      if (row.status === "processing") onStep("Analyzing your film");
      if (row.status === "queued") onStep("Waiting in line");
    }
    if (row.status === "done" && row.result) {
      const result = row.result as AIInsightResult;
      return { aiInsights: result, aiScore: clampScore(result.score) };
    }
    if (row.status === "failed") {
      throw new Error(row.error || "The AI breakdown failed. Try again in a moment.");
    }
  }
  throw new Error("The analysis is taking longer than expected. Your clip keeps analyzing in the cloud — check back soon.");
}

function clampScore(score: unknown): number {
  const n = typeof score === "number" ? Math.round(score) : 0;
  return Math.max(0, Math.min(100, n));
}
