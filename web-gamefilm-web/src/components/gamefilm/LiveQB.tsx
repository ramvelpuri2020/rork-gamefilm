import { useState } from "react";

import { Plus, Target } from "lucide-react";

import { useGameFilm } from "@/lib/store";
import { Card, PrimaryButton, StatTile } from "@/components/gamefilm/ui";

/**
 * Web approximation of the iPhone's Live QB tab: throw log with manual entry (a velocity reading
 * from a radar or the QB's own numbers) instead of on-device ball-arc tracking, which is
 * iOS Vision-only. Throws sync to the same account and chart on iPhone.
 */
export function LiveQBScreen() {
  const { throws, addThrow, gradeThrow, deleteThrow } = useGameFilm();
  const [session, setSession] = useState(false);
  const [adding, setAdding] = useState(false);
  const [velocity, setVelocity] = useState("55");
  const [airTime, setAirTime] = useState("1.2");
  const [distance, setDistance] = useState("15");

  const completed = throws.filter((t) => t.result === "complete").length;
  const graded = throws.filter((t) => t.result !== "pending");
  const avgVelo = throws.length > 0 ? throws.reduce((s, t) => s + t.velocityMph, 0) / throws.length : 0;
  const avgAir = throws.length > 0 ? throws.reduce((s, t) => s + t.airTime, 0) / throws.length : 0;

  function add() {
    addThrow({
      velocityMph: Number(velocity) || 0,
      airTime: Number(airTime) || 0,
      distanceYds: Number(distance) || 0,
      arcHeightYds: (Number(distance) || 0) * 0.18,
    });
    setAdding(false);
  }

  return (
    <div className="space-y-4">
      <Card className="flex items-center gap-3">
        <Target className="h-5 w-5 text-[#FF5A1F]" />
        <div className="flex-1">
          <h2 className="text-lg font-bold text-[#111111]">Live QB</h2>
          <p className="text-sm text-[#8A8A8E]">Log every throw — ball-arc tracking runs on iPhone.</p>
        </div>
        <button
          type="button"
          onClick={() => setSession((s) => !s)}
          className={`rounded-full px-4 py-2 text-sm font-semibold ${session ? "bg-[#111111] text-white" : "bg-[#FF5A1F] text-white"}`}
        >
          {session ? "End session" : "Start session"}
        </button>
      </Card>

      <div className="flex gap-2">
        <StatTile label="Velocity" value={avgVelo.toFixed(1)} unit="mph" />
        <StatTile label="Air time" value={avgAir.toFixed(2)} unit="s" />
        <StatTile label="Completions" value={`${completed}/${throws.length}`} />
      </div>

      <PrimaryButton onClick={() => setAdding(true)} disabled={!session}>
        <Plus className="h-5 w-5" /> Log a throw
      </PrimaryButton>

      {adding && (
        <Card className="space-y-3">
          <div className="grid grid-cols-3 gap-2">
            <NumberField label="Velo (mph)" value={velocity} onChange={setVelocity} />
            <NumberField label="Air time (s)" value={airTime} onChange={setAirTime} />
            <NumberField label="Depth (yd)" value={distance} onChange={setDistance} />
          </div>
          <div className="flex gap-2">
            <button type="button" onClick={add} className="h-11 flex-1 rounded-full bg-[#FF5A1F] text-sm font-semibold text-white">
              Add throw
            </button>
            <button type="button" onClick={() => setAdding(false)} className="h-11 flex-1 rounded-full bg-[#F3F3F4] text-sm font-semibold text-[#111111]">
              Cancel
            </button>
          </div>
        </Card>
      )}

      <div>
        <h3 className="mb-2 px-1 text-sm font-bold uppercase tracking-wider text-[#8A8A8E]">
          Recent throws {graded.length > 0 && `· ${Math.round((completed / graded.length) * 100)}% complete`}
        </h3>
        <div className="space-y-2">
          {throws.length === 0 && (
            <Card className="py-8 text-center text-sm text-[#8A8A8E]">Start a session and log your first throw.</Card>
          )}
          {throws.slice(0, 15).map((t) => (
            <Card key={t.id} className="flex items-center gap-3 !py-3">
              <span className="w-10 text-center text-lg font-bold tabular-nums text-[#111111]">{t.velocityMph.toFixed(0)}</span>
              <div className="min-w-0 flex-1">
                <div className="text-sm font-semibold text-[#111111]">Throw {t.number} · {t.distanceYds} yd · {t.airTime.toFixed(2)}s</div>
                <div className="text-xs text-[#8A8A8E]">{new Date(t.date).toLocaleString(undefined, { month: "short", day: "numeric", hour: "numeric", minute: "2-digit" })}</div>
              </div>
              <select
                value={t.result}
                onChange={(e) => gradeThrow(t.id, e.target.value as typeof t.result)}
                className="rounded-full bg-[#F3F3F4] px-3 py-1.5 text-xs font-semibold text-[#111111]"
              >
                <option value="pending">Grade…</option>
                <option value="complete">Complete</option>
                <option value="incomplete">Incomplete</option>
              </select>
              <button type="button" onClick={() => deleteThrow(t.id)} className="text-xs text-[#8A8A8E] underline">
                Remove
              </button>
            </Card>
          ))}
        </div>
      </div>

      <Card>
        <p className="text-sm text-[#8A8A8E]">
          The iPhone app measures velocity, air time and arc automatically with its camera. Here you log
          the numbers; everything still syncs, streaks and charts together.
        </p>
      </Card>
    </div>
  );
}

function NumberField({ label, value, onChange }: { label: string; value: string; onChange: (v: string) => void }) {
  return (
    <label className="block">
      <span className="mb-1 block text-[10px] font-bold uppercase tracking-wider text-[#8A8A8E]">{label}</span>
      <input
        type="number"
        inputMode="decimal"
        step="0.1"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className="h-10 w-full rounded-xl bg-[#F3F3F4] px-3 text-sm font-semibold tabular-nums text-[#111111] outline-none"
      />
    </label>
  );
}
