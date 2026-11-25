import { useRef, useState } from "react";

import { CheckCircle2, Film, Loader2, Sparkles, AlertCircle } from "lucide-react";

import { runAIInsights, probeVideo } from "@/lib/ai";
import { useAuth } from "@/hooks/useAuth";
import { useGameFilm, useVideoUploader } from "@/lib/store";
import type { Play, Position } from "@/lib/types";
import { Card, Chip, PositionPills, ScoreRing, SecondaryButton } from "@/components/gamefilm/ui";

type AIState =
  | { phase: "idle" }
  | { phase: "working"; step: string }
  | { phase: "done" }
  | { phase: "error"; message: string };

export function UploadScreen({ onOpenPlay }: { onOpenPlay: (play: Play) => void }) {
  const { user } = useAuth();
  const { addPlay, updateAI, savePlay, plays } = useGameFilm();
  const uploadVideo = useVideoUploader();
  const [position, setPosition] = useState<Position>("WR");
  const [aiState, setAIState] = useState<AIState>({ phase: "idle" });
  const [busy, setBusy] = useState(false);
  const inputRef = useRef<HTMLInputElement>(null);

  async function handleFile(file: File) {
    if (busy) return;
    if (!file.type.startsWith("video/")) {
      setAIState({ phase: "error", message: "That file is not a video." });
      return;
    }
    setBusy(true);
    try {
      let probe;
      try {
        probe = await probeVideo(file);
      } catch {
        setAIState({ phase: "error", message: "This file could not be read as a video." });
        return;
      }

      const play = addPlay({
        title: `Upload ${new Date().toLocaleDateString(undefined, { month: "short", day: "numeric" })}`,
        position,
        duration: Math.min(probe.duration, 60),
        width: probe.width || 1280,
        height: probe.height || 720,
        source: "uploaded",
      });

      setAIState({ phase: "working", step: "Uploading clip" });
      // 1. Private cloud copy, shared with the iPhone app.
      const ext = file.type.includes("webm") ? "webm" : "mp4";
      const uploaded = await uploadVideo(play, file, file.type || "video/mp4");
      if (uploaded) {
        savePlay({ ...play, videoUploaded: true, videoFileName: `${play.id}.${ext}` });
      }

      // 2. AI breakdown through the shared Edge Function.
      if (!user) return;
      const { aiInsights, aiScore } = await runAIInsights({
        userID: user.id,
        play,
        file,
        mime: file.type || "video/mp4",
        onStep: (step) => setAIState({ phase: "working", step }),
      });
      updateAI(play.id, aiInsights, aiScore);
      setAIState({ phase: "done" });
    } catch (err) {
      setAIState({
        phase: "error",
        message: err instanceof Error ? err.message : "The AI breakdown failed.",
      });
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-4">
      <Card className="flex items-center gap-4">
        <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-[#FF5A1F]/12">
          <Film className="h-6 w-6 text-[#FF5A1F]" />
        </div>
        <div className="min-w-0 flex-1">
          <h2 className="text-lg font-bold text-[#111111]">Upload your film</h2>
          <p className="text-sm text-[#8A8A8E]">Any clip of a rep — the AI coach reads it frame by frame.</p>
        </div>
      </Card>

      <Card>
        <div
          role="button"
          tabIndex={0}
          className="flex cursor-pointer flex-col items-center gap-2 rounded-2xl border-2 border-dashed border-[#E3E3E5] px-4 py-8 text-center transition-colors hover:border-[#FF5A1F]/40"
          onClick={() => inputRef.current?.click()}
          onKeyDown={(e) => e.key === "Enter" && inputRef.current?.click()}
          onDragOver={(e) => e.preventDefault()}
          onDrop={(e) => {
            e.preventDefault();
            const file = e.dataTransfer.files[0];
            if (file) void handleFile(file);
          }}
        >
          <input
            ref={inputRef}
            type="file"
            accept="video/*"
            className="hidden"
            onChange={(e) => {
              const file = e.target.files?.[0];
              if (file) void handleFile(file);
              e.target.value = "";
            }}
          />
          <p className="text-sm font-semibold text-[#111111]">Choose a clip</p>
          <p className="text-xs text-[#8A8A8E]">MP4 or WebM, up to a minute of action</p>
        </div>
        <div className="mt-4 flex items-center justify-between gap-3">
          <span className="text-xs font-semibold uppercase tracking-wider text-[#8A8A8E]">Position</span>
          <PositionPills value={position} onChange={(p) => setPosition(p as Position)} />
        </div>
      </Card>

      {aiState.phase !== "idle" && (
        <Card>
          <AIStatus state={aiState} onDismiss={() => setAIState({ phase: "idle" })} />
        </Card>
      )}

      <div>
        <h3 className="mb-2 px-1 text-sm font-bold uppercase tracking-wider text-[#8A8A8E]">Recent clips</h3>
        <div className="space-y-2">
          {plays.length === 0 && (
            <Card className="py-8 text-center text-sm text-[#8A8A8E]">
              No clips yet — your first breakdown is one upload away.
            </Card>
          )}
          {plays.slice(0, 12).map((play) => (
            <button
              key={play.id}
              type="button"
              onClick={() => onOpenPlay(play)}
              className="flex w-full items-center gap-3 rounded-3xl bg-white p-4 text-left shadow-[0_4px_12px_rgba(0,0,0,0.04)] transition-transform active:scale-[0.99]"
            >
              <ScoreRing score={play.aiScore ?? play.metrics.score} />
              <div className="min-w-0 flex-1">
                <div className="truncate text-[15px] font-semibold text-[#111111]">{play.title}</div>
                <div className="mt-1 flex items-center gap-2">
                  <Chip tone="accent">{play.position}</Chip>
                  {play.aiInsights ? (
                    <Chip tone="success">AI breakdown ready</Chip>
                  ) : (
                    <Chip>No AI yet</Chip>
                  )}
                </div>
              </div>
              <span className="shrink-0 text-xs tabular-nums text-[#8A8A8E]">
                {new Date(play.date).toLocaleDateString(undefined, { month: "short", day: "numeric" })}
              </span>
            </button>
          ))}
        </div>
      </div>
    </div>
  );
}

function AIStatus({ state, onDismiss }: { state: AIState; onDismiss: () => void }) {
  if (state.phase === "working") {
    return (
      <div className="flex items-center gap-2.5">
        <Loader2 className="h-5 w-5 shrink-0 animate-spin text-[#FF5A1F]" />
        <Sparkles className="h-4 w-4 shrink-0 text-[#FF5A1F]" />
        <span className="text-sm font-semibold text-[#111111]">{state.step}…</span>
        <span className="ml-auto text-xs text-[#8A8A8E]">Usually under a minute</span>
      </div>
    );
  }
  if (state.phase === "done") {
    return (
      <div className="flex items-center gap-3">
        <CheckCircle2 className="h-5 w-5 shrink-0 text-[#2FB36B]" />
        <span className="text-sm font-semibold text-[#111111]">AI breakdown ready — open the play in Analysis.</span>
        <button type="button" onClick={onDismiss} className="ml-auto text-xs text-[#8A8A8E] underline">
          Done
        </button>
      </div>
    );
  }
  if (state.phase !== "error") return null;
  return (
    <div className="space-y-3">
      <div className="flex items-start gap-3">
        <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-[#FF3B30]" />
        <span className="text-sm text-[#111111]">{state.message}</span>
      </div>
      <SecondaryButton onClick={onDismiss}>Try again</SecondaryButton>
    </div>
  );
}
