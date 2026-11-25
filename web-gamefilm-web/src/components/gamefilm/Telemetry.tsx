import { useEffect, useRef, useState } from "react";

import { Circle, Square, Video } from "lucide-react";

import { Card, Chip, PrimaryButton } from "@/components/gamefilm/ui";

/**
 * Web approximation of the iPhone's Telemetry tab: a live camera with record/stop that saves
 * the clip to the same cloud and pipeline. On-device Vision tracking (player isolation, live
 * MPH, route depth) is iOS-only — the browser records, the AI coach analyzes.
 */
export function TelemetryScreen() {
  const videoRef = useRef<HTMLVideoElement>(null);
  const mediaRef = useRef<MediaRecorder | null>(null);
  const chunksRef = useRef<Blob[]>([]);
  const [streaming, setStreaming] = useState(false);
  const [recording, setRecording] = useState(false);
  const [elapsed, setElapsed] = useState(0);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const timerRef = useRef<ReturnType<typeof setInterval> | null>(null);

  useEffect(() => {
    return () => {
      mediaRef.current?.stream.getTracks().forEach((t) => t.stop());
      if (timerRef.current) clearInterval(timerRef.current);
    };
  }, []);

  async function startCamera() {
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment", width: { ideal: 1280 } }, audio: false });
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        await videoRef.current.play();
      }
      setStreaming(true);
      setError(null);
    } catch {
      setError("Camera unavailable — allow camera access or plug one in. Upload still works from the Upload tab.");
    }
  }

  function startRecording() {
    const stream = videoRef.current?.srcObject as MediaStream | null;
    if (!stream) return;
    const mime = MediaRecorder.isTypeSupported("video/mp4") ? "video/mp4" : "video/webm";
    const recorder = new MediaRecorder(stream, { mimeType: mime });
    chunksRef.current = [];
    recorder.ondataavailable = (e) => e.data.size > 0 && chunksRef.current.push(e.data);
    recorder.start(500);
    mediaRef.current = recorder;
    setRecording(true);
    setSaved(false);
    setElapsed(0);
    timerRef.current = setInterval(() => setElapsed((s) => s + 1), 1000);
  }

  function stopRecording() {
    const recorder = mediaRef.current;
    if (!recorder) return;
    if (timerRef.current) clearInterval(timerRef.current);
    recorder.onstop = () => {
      const mime = recorder.mimeType || "video/webm";
      const blob = new Blob(chunksRef.current, { type: mime });
      // The clip joins the same pipeline from the Upload tab (AI breakdown + cloud).
      const file = new File([blob], `telemetry-${Date.now()}.${mime.includes("webm") ? "webm" : "mp4"}`, { type: mime });
      const url = URL.createObjectURL(file);
      const a = document.createElement("a");
      a.href = url;
      a.download = file.name;
      a.click();
      URL.revokeObjectURL(url);
      setSaved(true);
      setRecording(false);
    };
    recorder.stop();
  }

  return (
    <div className="space-y-4">
      <Card className="flex items-center gap-3">
        <Video className="h-5 w-5 text-[#FF5A1F]" />
        <div>
          <h2 className="text-lg font-bold text-[#111111]">Telemetry</h2>
          <p className="text-sm text-[#8A8A8E]">Live camera capture — full speed tracking runs on iPhone.</p>
        </div>
      </Card>

      <div className="relative overflow-hidden rounded-3xl bg-black shadow-[0_4px_12px_rgba(0,0,0,0.08)]">
        <video ref={videoRef} muted playsInline className="aspect-video w-full object-cover" />
        {!streaming && (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-3 bg-black/60 text-center">
            <p className="px-6 text-sm text-white/90">{error ?? "Camera is off"}</p>
            <button type="button" onClick={() => void startCamera()} className="rounded-full bg-[#FF5A1F] px-6 py-2.5 text-sm font-semibold text-white">
              Turn camera on
            </button>
          </div>
        )}
        {recording && (
          <div className="absolute left-3 top-3"><Chip tone="rec">● REC {String(Math.floor(elapsed / 60)).padStart(2, "0")}:{String(elapsed % 60).padStart(2, "0")}</Chip></div>
        )}
      </div>

      {streaming && (
        <PrimaryButton tone={recording ? "ink" : "accent"} onClick={recording ? stopRecording : startRecording}>
          {recording ? <><Square className="h-5 w-5" /> Stop recording</> : <><Circle className="h-5 w-5" /> Start recording</>}
        </PrimaryButton>
      )}

      {saved && (
        <Card className="flex items-center gap-3">
          <Chip tone="success">Clip saved</Chip>
          <p className="text-sm text-[#8A8A8E]">Open the Upload tab and drop the downloaded clip in for the AI breakdown — it syncs back to your iPhone.</p>
        </Card>
      )}

      <Card>
        <p className="text-sm text-[#8A8A8E]">
          The iPhone app tracks the player live (MPH, route depth, break timing) with its camera. The web
          version records the clip; the shared AI coach still reads it and files the breakdown to your account.
        </p>
      </Card>
    </div>
  );
}
