// ai-insights — generates AI insights for a finished breakdown.
//
// ONE place for the provider config: swap provider or model here and nowhere else.
// The app never holds the key; it calls this function with its Rork Auth JWT and
// the compressed clip's signed URL. Auth, Pro status, quota and rate limits are
// all checked server side.
import { requireAuth, createAdminClient, AuthError } from "../_shared/auth.ts";

// ── Provider config (the single knob) ────────────────────────────────────────
const PROVIDER = {
  endpoint: "https://generativelanguage.googleapis.com/v1beta/models",
  model: "gemini-4-hydrogen",
  apiKeyEnv: "GEMINI_API_KEY",
  costPer1MInputUsd: 0.75,
  costPer1MOutputUsd: 3.75,
  maxOutputTokens: 1600,
  temperature: 0.2,
};
// ── Limits ───────────────────────────────────────────────────────────────────
const FREE_INSIGHT_LIMIT = 1;            // AI analyses per free account
const MAX_JOBS_PER_HOUR = 5;             // rate limit per user
const MAX_VIDEO_BYTES = 25 * 1024 * 1024;
const ENTITLEMENT_ID = "GameFilm Pro";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

interface TrackingPayload {
  metrics: Record<string, unknown>;
  context?: Record<string, unknown>;
  video_url?: string;
  frames?: { second: number; jpeg_b64: string }[];
}

function json(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function errorResponse(status: number, code: string, message: string) {
  return json(status, { error: code, message });
}

async function isPro(userId: string): Promise<boolean> {
  const rcKey = Deno.env.get("REVENUECAT_SECRET_KEY");
  if (!rcKey) return false;
  try {
    // The app logs in to RevenueCat with the Rork user id, so the subscriber id IS the user id.
    const res = await fetch(
      `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`,
      { headers: { Authorization: `Bearer ${rcKey}` } },
    );
    if (!res.ok) return false;
    const data = await res.json();
    return data?.subscriber?.entitlements?.[ENTITLEMENT_ID]?.isActive === true;
  } catch {
    return false;
  }
}

function buildPrompt(payload: TrackingPayload): string {
  const ctx = payload.context ?? {};
  const ctxLines = Object.entries(ctx)
    .filter(([, v]) => v !== null && v !== undefined && v !== "")
    .map(([k, v]) => `- ${k}: ${v}`)
    .join("\n");
  return `You are an elite football position coach writing a film breakdown for a player.

TRACKING DATA (measured by computer vision — these numbers are ground truth, with units):
${JSON.stringify(payload.metrics, null, 2)}
${ctxLines ? `\nPLAYER CONTEXT:\n${ctxLines}` : ""}

RULES:
- Base every number you mention on the tracking data above. NEVER invent or estimate measurements that are not in the data.
- Use the video ONLY for what the numbers cannot show: technique, body positioning, stance, and what the defense did.
- If the video is unclear or you cannot see something, say so instead of guessing.

Respond ONLY with JSON in exactly this shape:
{
  "summary": "2-3 sentence coaching summary",
  "strengths": ["strength 1", "strength 2"],
  "issues": [{"title": "short title", "detail": "what went wrong and the fix", "timestamp_seconds": null}],
  "drills": [{"name": "drill name", "why": "why this drill fixes it"}],
  "score": 78
}
"score" is 0-100 for this rep. "timestamp_seconds" is a number or null. Keep each string short and concrete. 2-4 strengths, 2-3 issues, 2-3 drills.`;
}

async function callGemini(prompt: string, mediaParts: Record<string, unknown>[]): Promise<{ text: string; promptTokens: number; completionTokens: number }> {
  const parts: Record<string, unknown>[] = [{ text: prompt }, ...mediaParts];
  const res = await fetch(`${PROVIDER.endpoint}/${PROVIDER.model}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-goog-api-key": Deno.env.get(PROVIDER.apiKeyEnv)! },
    body: JSON.stringify({
      contents: [{ parts }],
      generationConfig: {
        temperature: PROVIDER.temperature,
        maxOutputTokens: PROVIDER.maxOutputTokens,
        responseMimeType: "application/json",
      },
    }),
  });
  if (!res.ok) {
    throw new Error(`provider ${res.status}: ${(await res.text()).slice(0, 300)}`);
  }
  const data = await res.json();
  const text = (data?.candidates?.[0]?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "").join("");
  const usage = data?.usageMetadata ?? {};
  return {
    text,
    promptTokens: Number(usage.promptTokenCount ?? 0),
    completionTokens: Number(usage.candidatesTokenCount ?? 0),
  };
}

function clampScore(raw: unknown): number {
  const n = Number(raw);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.min(100, Math.round(n)));
}

function parseResult(raw: string): Record<string, unknown> | null {
  try {
    const cleaned = raw.replace(/^```(?:json)?\s*/m, "").replace(/```\s*$/m, "").trim();
    const r = JSON.parse(cleaned) as Record<string, unknown>;
    if (typeof r.summary !== "string" || !Array.isArray(r.strengths)) return null;
    return {
      summary: String(r.summary).slice(0, 800),
      strengths: r.strengths.slice(0, 6).map((s) => String(s).slice(0, 200)),
      issues: (Array.isArray(r.issues) ? r.issues : []).slice(0, 6).map((i) => ({
        title: String((i as Record<string, unknown>).title ?? "Issue").slice(0, 120),
        detail: String((i as Record<string, unknown>).detail ?? "").slice(0, 500),
        timestamp_seconds: Number.isFinite(Number((i as Record<string, unknown>).timestamp_seconds))
          ? Number((i as Record<string, unknown>).timestamp_seconds) : null,
      })),
      drills: (Array.isArray(r.drills) ? r.drills : []).slice(0, 6).map((d) => ({
        name: String((d as Record<string, unknown>).name ?? "").slice(0, 120),
        why: String((d as Record<string, unknown>).why ?? "").slice(0, 400),
      })),
      score: clampScore(r.score),
    };
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
  if (req.method !== "POST") return errorResponse(405, "method", "POST only");
  try {
    const user = await requireAuth(req);
    const admin = createAdminClient();
    const body = await req.json() as TrackingPayload & { job_id?: string; play_id?: string };

    // The job row (created by the app under RLS) is the source of truth.
    const { data: job, error: jobErr } = await admin.from("ai_insight_jobs")
      .select("id, user_id, play_id, status").eq("id", body.job_id!).maybeSingle();
    if (jobErr || !job) return errorResponse(404, "job", "Unknown job");
    if (job.user_id !== user.userId) return errorResponse(403, "job", "Not your job");

    // Rate limit: jobs this user started in the last hour.
    const hourAgo = new Date(Date.now() - 3600_000).toISOString();
    const { count: recent } = await admin.from("ai_insight_jobs")
      .select("id", { count: "exact", head: true }).eq("user_id", user.userId).gte("created_at", hourAgo);
    if ((recent ?? 0) >= MAX_JOBS_PER_HOUR) {
      return errorResponse(429, "rate_limited", "Too many analyses this hour. Try again later.");
    }

    // Free quota: completed analyses per account (Pro is unlimited).
    const { count: done } = await admin.from("ai_insight_jobs")
      .select("id", { count: "exact", head: true }).eq("user_id", user.userId).eq("status", "done");
    const pro = await isPro(user.userId);
    if (!pro && (done ?? 0) >= FREE_INSIGHT_LIMIT) {
      await admin.from("ai_insight_jobs").update({ status: "failed", error: "free_limit", updated_at: new Date().toISOString() }).eq("id", job.id);
      return errorResponse(403, "free_limit", "The free plan includes 1 AI analysis. Upgrade to Game Film Pro for unlimited.");
    }

    await admin.from("ai_insight_jobs")
      .update({ status: "processing", updated_at: new Date().toISOString() }).eq("id", job.id);

    // Inline video is the primary path; ordered frames are the fallback when
    // the clip is too large to send as video.
    const mediaParts: Record<string, unknown>[] = [];
    if (body.video_url) {
      const res = await fetch(body.video_url);
      if (res.ok) {
        const buf = await res.arrayBuffer();
        if (buf.byteLength <= MAX_VIDEO_BYTES) {
          mediaParts.push({ inline_data: { mime_type: "video/mp4", data: btoa(String.fromCharCode(...new Uint8Array(buf))) } });
        }
      }
    }
    if (mediaParts.length === 0 && body.frames?.length) {
      for (const frame of body.frames.slice(0, 40)) {
        mediaParts.push({ text: `[frame at second ${frame.second}]` });
        mediaParts.push({ inline_data: { mime_type: "image/jpeg", data: frame.jpeg_b64 } });
      }
    }

    const prompt = buildPrompt(body);
    let result: Record<string, unknown> | null = null;
    let usage = { promptTokens: 0, completionTokens: 0 };
    let lastError = "";
    for (let attempt = 0; attempt < 2 && !result; attempt++) {
      try {
        const r = await callGemini(prompt, mediaParts);
        usage = r;
        result = parseResult(r.text);
        if (!result) lastError = "malformed JSON from model";
      } catch (e) {
        lastError = e instanceof Error ? e.message : String(e);
      }
    }

    if (!result) {
      await admin.from("ai_insight_jobs").update({
        status: "failed", error: lastError.slice(0, 500), prompt_tokens: usage.promptTokens,
        completion_tokens: usage.completionTokens, updated_at: new Date().toISOString(),
      }).eq("id", job.id);
      return errorResponse(502, "model", lastError);
    }

    const cost = (usage.promptTokens / 1e6) * PROVIDER.costPer1MInputUsd +
      (usage.completionTokens / 1e6) * PROVIDER.costPer1MOutputUsd;
    await admin.from("ai_insight_jobs").update({
      status: "done", result, prompt_tokens: usage.promptTokens, completion_tokens: usage.completionTokens,
      cost_estimate_usd: Math.round(cost * 100000) / 100000, updated_at: new Date().toISOString(),
    }).eq("id", job.id);

    // Score lands on the play so Progress can chart it over time.
    await admin.from("plays").update({
      ai_insights: result, ai_score: result.score, updated_at: new Date().toISOString(),
    }).eq("id", body.play_id!).eq("user_id", user.userId);

    return json(200, { ok: true });
  } catch (e) {
    if (e instanceof AuthError) return errorResponse(401, "unauthenticated", e.message);
    return errorResponse(500, "internal", e instanceof Error ? e.message : String(e));
  }
});
