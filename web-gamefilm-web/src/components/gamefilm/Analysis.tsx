import { useEffect, useRef, useState } from "react";

import { Sparkles, Check, TriangleAlert, Dumbbell, Trash2, Pencil } from "lucide-react";

import { useGameFilm } from "@/lib/store";
import type { Play } from "@/lib/types";
import { Card, Chip, LineChart, PrimaryButton, ScoreRing, StatTile, VectorField, INK, SECONDARY, SUCCESS, ACCENT } from "@/components/gamefilm/ui";

export function AnalysisScreen({ play, onBack }: { play: Play; onBack: () => void }) {
  const { videoUrlFor, renamePlay, deletePlay } = useGameFilm();
  const videoRef = useRef<HTMLVideoElement>(null);
  const [videoURL, setVideoURL] = useState<string | null>(null);
  const [editing, setEditing] = useState(false);
  const [draftTitle, setDraftTitle] = useState(play.title);

  useEffect(() => {
    let cancelled = false;
    void videoUrlFor(play).then((url) => {
      if (!cancelled) setVideoURL(url);
    });
    return () => {
      cancelled = true;
    };
  }, [play, videoUrlFor]);

  function seekTo(seconds: number | null) {
    if (seconds === null || !videoRef.current) return;
    videoRef.current.currentTime = seconds;
    void videoRef.current.play();
    videoRef.current.scrollIntoView({ behavior: "smooth", block: "center" });
  }

  const m = play.metrics;
  const ai = play.aiInsights;

  return (
    <div className="space-y-4">
      <div className="flex items-center gap-2">
        <button type="button" onClick={onBack} className="rounded-full bg-white px-3 py-1.5 text-sm font-semibold shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          ← Upload
        </button>
        {editing ? (
          <div className="flex flex-1 items-center gap-2">
            <input
              autoFocus
              value={draftTitle}
              onChange={(e) => setDraftTitle(e.target.value)}
              className="h-9 flex-1 rounded-full bg-white px-4 text-sm font-semibold shadow-[0_4px_12px_rgba(0,0,0,0.04)] outline-none"
            />
            <button
              type="button"
              className="rounded-full bg-[#111111] px-4 py-1.5 text-sm font-semibold text-white"
              onClick={() => {
                renamePlay(play.id, draftTitle.trim() || play.title);
                setEditing(false);
              }}
            >
              Save
            </button>
          </div>
        ) : (
          <h2 className="flex-1 truncate text-lg font-bold" style={{ color: INK }}>{play.title}</h2>
        )}
        {!editing && (
          <>
            <button type="button" aria-label="Rename" onClick={() => setEditing(true)} className="rounded-full bg-white p-2 shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
              <Pencil className="h-4 w-4 text-[#8A8A8E]" />
            </button>
            <button
              type="button"
              aria-label="Delete"
              onClick={() => {
                deletePlay(play.id);
                onBack();
              }}
              className="rounded-full bg-white p-2 shadow-[0_4px_12px_rgba(0,0,0,0.04)]"
            >
              <Trash2 className="h-4 w-4 text-[#FF3B30]" />
            </button>
          </>
        )}
      </div>

      {/* Replay card: the video, or the vector field fallback for plays recorded on iPhone without one. */}
      {videoURL ? (
        <div className="overflow-hidden rounded-3xl bg-black shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          <video
            ref={videoRef}
            src={videoURL}
            controls
            playsInline
            className="max-h-[420px] w-full"
          />
        </div>
      ) : (
        <div className="relative">
          <VectorField className="aspect-video w-full" />
          <span className="absolute inset-0 flex items-center justify-center text-sm font-semibold text-white/90">
            Video lives on the recording device
          </span>
        </div>
      )}

      {/* Metric tiles, matching the Analysis tab. */}
      <div className="flex gap-2">
        <StatTile label="Top speed" value={m.topSpeedMph.toFixed(1)} unit="mph" />
        <StatTile label="Route depth" value={m.routeDepthYds.toFixed(1)} unit="yd" />
        <StatTile label="Break" value={m.breakDuration ? `${m.breakDuration.toFixed(2)}s` : "—"} />
      </div>

      <Card className="flex items-center gap-4">
        <ScoreRing score={play.aiScore ?? m.score} size={84} label="Play" />
        <div>
          <div className="text-[15px] font-bold" style={{ color: INK }}>{ai ? `AI score ${ai.score}` : m.headline}</div>
          <p className="mt-0.5 text-sm text-[#8A8A8E]">
            {ai ? ai.summary : m.score > 0 ? "Tracked metrics from the iPhone app." : "Run an AI breakdown from Upload for the full coach read."}
          </p>
        </div>
      </Card>

      {ai && <AIBreakdownCard ai={ai} onSeek={seekTo} />}

      {ai && (
        <Card>
          <h3 className="mb-3 text-sm font-bold uppercase tracking-wider" style={{ color: SECONDARY }}>AI score trend</h3>
          <LineChart points={[{ x: new Date(play.date), y: ai.score }]} />
          <p className="text-xs" style={{ color: SECONDARY }}>Scores from every play chart here as you add them.</p>
        </Card>
      )}

      {videoURL && (
        <PrimaryButton onClick={() => videoRef.current?.play()}>Replay the rep</PrimaryButton>
      )}
    </div>
  );
}

/** The "AI coach breakdown" card: summary, strengths, timestamp-tappable issues, drills. */
export function AIBreakdownCard({ ai, onSeek }: { ai: NonNullable<Play["aiInsights"]>; onSeek: (seconds: number | null) => void }) {
  return (
    <Card>
      <div className="mb-3 flex items-center gap-2">
        <Sparkles className="h-5 w-5" style={{ color: ACCENT }} />
        <h3 className="text-[15px] font-bold" style={{ color: INK }}>AI coach breakdown</h3>
        <div className="ml-auto"><ScoreRing score={ai.score} size={44} /></div>
      </div>

      <p className="text-sm leading-relaxed" style={{ color: INK }}>{ai.summary}</p>

      {ai.strengths.length > 0 && (
        <div className="mt-4 space-y-2">
          <h4 className="text-xs font-bold uppercase tracking-wider" style={{ color: SUCCESS }}>Strengths</h4>
          {ai.strengths.map((s, i) => (
            <div key={i} className="flex items-start gap-2">
              <Check className="mt-0.5 h-4 w-4 shrink-0" style={{ color: SUCCESS }} />
              <span className="text-sm" style={{ color: INK }}>{s}</span>
            </div>
          ))}
        </div>
      )}

      {ai.issues.length > 0 && (
        <div className="mt-4 space-y-2">
          <h4 className="text-xs font-bold uppercase tracking-wider" style={{ color: ACCENT }}>Fix next</h4>
          {ai.issues.map((issue, i) => (
            <button
              key={i}
              type="button"
              onClick={() => onSeek(issue.timestamp_seconds)}
              className="flex w-full items-start gap-2 rounded-2xl bg-[#F3F3F4] p-3 text-left transition-transform active:scale-[0.99]"
            >
              <TriangleAlert className="mt-0.5 h-4 w-4 shrink-0" style={{ color: ACCENT }} />
              <span className="min-w-0 flex-1">
                <span className="block text-sm font-semibold" style={{ color: INK }}>{issue.title}</span>
                <span className="block text-sm" style={{ color: SECONDARY }}>{issue.detail}</span>
              </span>
              {issue.timestamp_seconds !== null && (
                <Chip tone="accent">{issue.timestamp_seconds}s</Chip>
              )}
            </button>
          ))}
        </div>
      )}

      {ai.drills.length > 0 && (
        <div className="mt-4 space-y-2">
          <h4 className="flex items-center gap-1.5 text-xs font-bold uppercase tracking-wider" style={{ color: SECONDARY }}>
            <Dumbbell className="h-3.5 w-3.5" /> Drills
          </h4>
          {ai.drills.map((d, i) => (
            <div key={i} className="rounded-2xl bg-[#F3F3F4] p-3">
              <span className="block text-sm font-semibold" style={{ color: INK }}>{d.name}</span>
              <span className="block text-sm" style={{ color: SECONDARY }}>{d.why}</span>
            </div>
          ))}
        </div>
      )}
    </Card>
  );
}
