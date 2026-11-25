import { Upload, Video, Target, PlayCircle, TrendingUp } from "lucide-react";

import { INK, SECONDARY, ACCENT } from "@/components/gamefilm/ui";

export type Tab = "upload" | "telemetry" | "liveqb" | "analysis" | "progress";

const TABS: { id: Tab; label: string; icon: typeof Upload }[] = [
  { id: "upload", label: "Upload", icon: Upload },
  { id: "telemetry", label: "Telemetry", icon: Video },
  { id: "liveqb", label: "Live QB", icon: Target },
  { id: "analysis", label: "Analysis", icon: PlayCircle },
  { id: "progress", label: "Progress", icon: TrendingUp },
];

export function TabBar({ active, onChange }: { active: Tab; onChange: (t: Tab) => void }) {
  return (
    <nav className="fixed inset-x-0 bottom-0 z-20 border-t border-black/5 bg-white/94 backdrop-blur" style={{ backdropFilter: "blur(12px)" }}>
      <div className="mx-auto flex max-w-2xl">
        {TABS.map(({ id, label, icon: Icon }) => (
          <button
            key={id}
            type="button"
            onClick={() => onChange(id)}
            className="flex flex-1 flex-col items-center gap-0.5 py-2"
            style={{ color: active === id ? ACCENT : SECONDARY }}
          >
            <Icon className="h-6 w-6" strokeWidth={active === id ? 2.4 : 2} />
            <span className="text-[10px] font-semibold">{label}</span>
          </button>
        ))}
      </div>
    </nav>
  );
}

export function Shell({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div className="min-h-screen bg-[#EDEDEE]">
      <header className="sticky top-0 z-10 bg-[#EDEDEE]/94 px-4 pb-2 pt-6 backdrop-blur" style={{ backdropFilter: "blur(12px)" }}>
        <div className="mx-auto max-w-2xl">
          <h1 className="text-[32px] font-extrabold leading-tight tracking-tight" style={{ color: INK }}>{title}</h1>
        </div>
      </header>
      <main className="mx-auto max-w-2xl px-4 pb-28 pt-2">{children}</main>
    </div>
  );
}
