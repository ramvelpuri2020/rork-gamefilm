import { useMemo } from "react";

import { Flame, RefreshCw, LogOut } from "lucide-react";

import { signOut, useAuth } from "@/hooks/useAuth";
import { useGameFilm } from "@/lib/store";
import { Card, Chip, LineChart, ScoreRing, INK, SECONDARY, SUCCESS } from "@/components/gamefilm/ui";

const DAILY_GOAL = 5;

export function ProgressScreen() {
  const { user } = useAuth();
  const { plays, throws, dailyReps, syncState, syncMessage, syncNow, repsOn } = useGameFilm();

  const initials = (user?.name ?? user?.email ?? "?")
    .split(" ")
    .map((w) => w[0])
    .slice(0, 2)
    .join("")
    .toUpperCase();

  // Consistency: last 7 weekday tiles with flame intensity by reps.
  const week = useMemo(() => {
    const days: { date: Date; reps: number }[] = [];
    for (let i = 6; i >= 0; i--) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      days.push({ date: d, reps: repsOn(d) });
    }
    return days;
  }, [repsOn]);

  const streak = useMemo(() => {
    let count = 0;
    for (let i = 0; i < 365; i++) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      if (repsOn(d) > 0) count++;
      else if (i > 0) break;
      // today may still be empty; the streak can live on yesterday
    }
    return count;
  }, [repsOn]);

  const scorePoints = useMemo(
    () =>
      plays
        .filter((p) => p.aiScore !== null)
        .map((p) => ({ x: new Date(p.date), y: p.aiScore ?? 0 }))
        .sort((a, b) => a.x.getTime() - b.x.getTime()),
    [plays],
  );

  const todayReps = repsOn(new Date());
  const todayPct = Math.min(todayReps / DAILY_GOAL, 1);

  const syncLabel = { signedOut: "Signed out", offline: "Offline", syncing: "Syncing", synced: "Synced", failed: "Sync failed" }[syncState];
  const syncTone = syncState === "synced" ? "success" : syncState === "failed" || syncState === "offline" ? "rec" : "chip";

  return (
    <div className="space-y-4">
      {/* Account card, like the Progress tab header. */}
      <Card className="flex items-center gap-3">
        <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-[#FF5A1F]/12 text-sm font-bold text-[#FF5A1F]">
          {initials || "GF"}
        </div>
        <div className="min-w-0 flex-1">
          <div className="truncate text-[15px] font-bold" style={{ color: INK }}>{user?.name ?? user?.email ?? "Player"}</div>
          <div className="mt-0.5 flex items-center gap-2">
            <Chip tone={syncTone as "success" | "rec" | "chip"}>{syncLabel}</Chip>
            {syncState === "failed" && syncMessage && (
              <span className="truncate text-xs text-[#8A8A8E]">{syncMessage}</span>
            )}
          </div>
        </div>
        <button type="button" aria-label="Sync now" onClick={syncNow} className="rounded-full bg-[#F3F3F4] p-2.5">
          <RefreshCw className={`h-4 w-4 text-[#111111] ${syncState === "syncing" ? "animate-spin" : ""}`} />
        </button>
        <button
          type="button"
          aria-label="Sign out"
          onClick={() => signOut()}
          className="rounded-full bg-[#F3F3F4] p-2.5"
        >
          <LogOut className="h-4 w-4 text-[#111111]" />
        </button>
      </Card>

      <div className="flex gap-2">
        <Card className="flex items-center gap-4">
          <ScoreRing score={todayPct * 100} size={72} label={`${todayReps}/${DAILY_GOAL}`} />
          <div>
            <div className="text-[15px] font-bold" style={{ color: INK }}>Daily goal</div>
            <p className="text-sm text-[#8A8A8E]">{DAILY_GOAL} reps a day keeps the streak alive.</p>
          </div>
        </Card>
      </div>

      <Card>
        <div className="mb-3 flex items-center gap-2">
          <Flame className="h-4 w-4" style={{ color: SUCCESS }} />
          <h3 className="text-sm font-bold uppercase tracking-wider" style={{ color: SECONDARY }}>Consistency · {streak} day streak</h3>
        </div>
        <div className="flex gap-2">
          {week.map(({ date, reps }) => {
            const intensity = Math.min(reps / DAILY_GOAL, 1);
            const letter = ["S", "M", "T", "W", "T", "F", "S"][date.getDay()];
            return (
              <div key={date.toISOString()} className="flex flex-1 flex-col items-center gap-1">
                <div
                  className="flex h-11 w-full items-center justify-center rounded-xl text-xs font-bold"
                  style={{
                    backgroundColor: reps > 0 ? `rgba(47,179,107,${0.15 + intensity * 0.85})` : "#F3F3F4",
                    color: reps > 0 ? "#FFFFFF" : SECONDARY,
                  }}
                >
                  {reps > 0 ? reps : "·"}
                </div>
                <span className="text-[10px] font-semibold" style={{ color: SECONDARY }}>{letter}</span>
              </div>
            );
          })}
        </div>
      </Card>

      <Card>
        <h3 className="mb-3 text-sm font-bold uppercase tracking-wider" style={{ color: SECONDARY }}>Film score</h3>
        <LineChart points={scorePoints} />
        <p className="mt-1 text-xs" style={{ color: SECONDARY }}>AI score per play, oldest to newest.</p>
      </Card>

      <div className="grid grid-cols-2 gap-2">
        <Card className="text-center">
          <div className="text-2xl font-bold tabular-nums" style={{ color: INK }}>{plays.length}</div>
          <div className="text-[11px] font-semibold uppercase tracking-wider" style={{ color: SECONDARY }}>Plays</div>
        </Card>
        <Card className="text-center">
          <div className="text-2xl font-bold tabular-nums" style={{ color: INK }}>{throws.length}</div>
          <div className="text-[11px] font-semibold uppercase tracking-wider" style={{ color: SECONDARY }}>Throws</div>
        </Card>
      </div>

      {dailyReps && Object.keys(dailyReps).length === 0 && plays.length === 0 && throws.length === 0 && (
        <Card className="text-center text-sm text-[#8A8A8E]">Everything you do on iPhone shows up here too.</Card>
      )}
    </div>
  );
}
