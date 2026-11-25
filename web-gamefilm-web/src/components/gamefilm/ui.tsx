// Shared GameFilm UI primitives — the light design contract: canvas #EDEDEE, white radius-24
// cards, ink #111111, orange #FF5A1F accent, tabular numbers everywhere a stat shows.

import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

export const CANVAS = "#EDEDEE";
export const INK = "#111111";
export const ACCENT = "#FF5A1F";
export const SUCCESS = "#2FB36B";
export const SECONDARY = "#8A8A8E";

export function Card({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <div
      className={cn("rounded-3xl bg-white p-5", className)}
      style={{ boxShadow: "0 4px 12px rgba(0,0,0,0.04)" }}
    >
      {children}
    </div>
  );
}

export function Chip({ children, tone = "chip" }: { children: ReactNode; tone?: "chip" | "accent" | "success" | "rec" }) {
  const tones = {
    chip: "bg-[#F3F3F4] text-[#111111]",
    accent: "bg-[#FF5A1F]/12 text-[#FF5A1F]",
    success: "bg-[#2FB36B]/12 text-[#2FB36B]",
    rec: "bg-[#FF3B30] text-white",
  };
  return (
    <span className={cn("inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[11px] font-semibold tracking-wide", tones[tone])}>
      {children}
    </span>
  );
}

/** Big score ring: orange while empty-ish, green when it reads as a good rep. */
export function ScoreRing({ score, size = 56, label }: { score: number; size?: number; label?: string }) {
  const stroke = size >= 80 ? 8 : 6;
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  const pct = Math.max(0, Math.min(100, score)) / 100;
  const color = score >= 70 ? SUCCESS : ACCENT;
  return (
    <div className="relative inline-flex items-center justify-center" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90">
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="#F3F3F4" strokeWidth={stroke} />
        <circle
          cx={size / 2}
          cy={size / 2}
          r={r}
          fill="none"
          stroke={color}
          strokeWidth={stroke}
          strokeLinecap="round"
          strokeDasharray={c}
          strokeDashoffset={c * (1 - pct)}
          style={{ transition: "stroke-dashoffset 600ms ease" }}
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center leading-none">
        <span className="font-bold tabular-nums" style={{ fontSize: size * 0.3, color: INK }}>
          {Math.round(score)}
        </span>
        {label && <span className="text-[9px] font-semibold uppercase tracking-wider" style={{ color: SECONDARY }}>{label}</span>}
      </div>
    </div>
  );
}

/** Position pills row: selected is a black capsule, like PillSegmented. */
export function PositionPills({ value, onChange }: { value: string; onChange: (p: string) => void }) {
  return (
    <div className="inline-flex rounded-full bg-[#F3F3F4] p-1">
      {["QB", "WR", "RB", "DB"].map((p) => (
        <button
          key={p}
          type="button"
          onClick={() => onChange(p)}
          className={cn(
            "rounded-full px-4 py-1.5 text-sm font-semibold transition-colors",
            value === p ? "bg-[#111111] text-white" : "text-[#8A8A8E] hover:text-[#111111]",
          )}
        >
          {p}
        </button>
      ))}
    </div>
  );
}

export function StatTile({ label, value, unit }: { label: string; value: string; unit?: string }) {
  return (
    <Card className="flex-1 p-4 text-center">
      <div className="text-xl font-bold tabular-nums" style={{ color: INK }}>
        {value}
        {unit && <span className="ml-0.5 text-xs font-semibold" style={{ color: SECONDARY }}>{unit}</span>}
      </div>
      <div className="mt-0.5 text-[11px] font-semibold uppercase tracking-wider" style={{ color: SECONDARY }}>{label}</div>
    </Card>
  );
}

export function PrimaryButton({ children, onClick, disabled, tone = "accent", className }: {
  children: ReactNode;
  onClick?: () => void;
  disabled?: boolean;
  tone?: "accent" | "ink";
  className?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={cn(
        "flex h-14 w-full items-center justify-center gap-2 rounded-full text-base font-semibold text-white transition-transform active:scale-[0.98] disabled:opacity-50",
        tone === "accent" ? "bg-[#FF5A1F]" : "bg-[#111111]",
        className,
      )}
    >
      {children}
    </button>
  );
}

export function SecondaryButton({ children, onClick, disabled, className }: {
  children: ReactNode;
  onClick?: () => void;
  disabled?: boolean;
  className?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={cn(
        "flex h-12 w-full items-center justify-center gap-2 rounded-full bg-white text-[15px] font-semibold text-[#111111] shadow-[0_4px_12px_rgba(0,0,0,0.04)] transition-transform active:scale-[0.98] disabled:opacity-50",
        className,
      )}
    >
      {children}
    </button>
  );
}

/** Simple SVG line chart (Film score over time), orange, like the Swift Charts card. */
export function LineChart({ points, height = 120 }: { points: { x: Date; y: number }[]; height?: number }) {
  if (points.length < 2) {
    return (
      <div className="flex h-[120px] items-center justify-center text-sm" style={{ color: SECONDARY }}>
        Two scored plays make a trend — keep going.
      </div>
    );
  }
  const w = 320;
  const pad = 8;
  const xs = points.map((p) => p.x.getTime());
  const minX = Math.min(...xs);
  const maxX = Math.max(...xs);
  const spanX = Math.max(maxX - minX, 1);
  const path = points
    .map((p, i) => {
      const x = pad + ((p.x.getTime() - minX) / spanX) * (w - pad * 2);
      const y = pad + (1 - p.y / 100) * (height - pad * 2);
      return `${i === 0 ? "M" : "L"}${x.toFixed(1)},${y.toFixed(1)}`;
    })
    .join(" ");
  const area = `${path} L${(w - pad).toFixed(1)},${height - pad} L${pad},${height - pad} Z`;
  return (
    <svg viewBox={`0 0 ${w} ${height}`} className="w-full">
      <path d={area} fill={ACCENT} opacity="0.08" />
      <path d={path} fill="none" stroke={ACCENT} strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" />
      {points.map((p, i) => {
        const x = pad + ((p.x.getTime() - minX) / spanX) * (w - pad * 2);
        const y = pad + (1 - p.y / 100) * (height - pad * 2);
        return <circle key={i} cx={x} cy={y} r="3" fill={ACCENT} />;
      })}
    </svg>
  );
}

/** Vector field replay card for plays without video (matches the iOS fallback). */
export function VectorField({ className }: { className?: string }) {
  return (
    <div className={cn("relative overflow-hidden rounded-3xl bg-[#DCE7D8]", className)}>
      <svg viewBox="0 0 400 225" className="h-full w-full">
        {[45, 90, 135, 180].map((y) => (
          <line key={y} x1="0" y1={y} x2="400" y2={y} stroke="white" strokeWidth="1.5" />
        ))}
        <line x1="0" y1="0" x2="0" y2="225" stroke="white" strokeWidth="4" />
        <line x1="400" y1="0" x2="400" y2="225" stroke="white" strokeWidth="4" />
      </svg>
    </div>
  );
}
