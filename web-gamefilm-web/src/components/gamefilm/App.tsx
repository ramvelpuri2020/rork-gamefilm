import { useState } from "react";

import { AuthProvider, useAuth } from "@/hooks/useAuth";
import { GameFilmProvider, useGameFilm } from "@/lib/store";
import type { Play } from "@/lib/types";
import { Shell, TabBar, type Tab } from "@/components/gamefilm/Shell";
import { SignInScreen } from "@/components/gamefilm/SignIn";
import { UploadScreen } from "@/components/gamefilm/Upload";
import { TelemetryScreen } from "@/components/gamefilm/Telemetry";
import { LiveQBScreen } from "@/components/gamefilm/LiveQB";
import { AnalysisScreen } from "@/components/gamefilm/Analysis";
import { ProgressScreen } from "@/components/gamefilm/Progress";

export function GameFilmApp() {
  return (
    <AuthProvider>
      <GameFilmProvider>
        <Root />
      </GameFilmProvider>
    </AuthProvider>
  );
}

function Root() {
  const { user, isLoading } = useAuth();
  const [tab, setTab] = useState<Tab>("upload");
  const [openPlay, setOpenPlay] = useState<Play | null>(null);
  const { syncState } = useGameFilm();

  if (isLoading) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-[#EDEDEE]">
        <span className="text-sm font-semibold text-[#8A8A8E]">GameFilm…</span>
      </div>
    );
  }

  if (!user) return <SignInScreen />;

  const effectiveTab: Tab = tab === "analysis" && !openPlay ? "upload" : tab;

  return (
    <>
      <Shell
        title={
          effectiveTab === "analysis" && openPlay
            ? "Analysis"
            : { upload: "Upload", telemetry: "Telemetry", liveqb: "Live QB", analysis: "Analysis", progress: "Progress" }[effectiveTab] ?? "GameFilm"
        }
      >
        {effectiveTab === "upload" && <UploadScreen onOpenPlay={(p) => { setOpenPlay(p); setTab("analysis"); }} />}
        {effectiveTab === "telemetry" && <TelemetryScreen />}
        {effectiveTab === "liveqb" && <LiveQBScreen />}
        {effectiveTab === "analysis" && openPlay && <AnalysisScreen play={openPlay} onBack={() => { setOpenPlay(null); setTab("upload"); }} />}
        {effectiveTab === "progress" && <ProgressScreen />}
        {syncState === "offline" && (
          <p className="mt-4 text-center text-xs text-[#8A8A8E]">Offline — changes save here and sync when you reconnect.</p>
        )}
      </Shell>
      <TabBar active={effectiveTab} onChange={(t) => { setTab(t); if (t !== "analysis") setOpenPlay(null); }} />
    </>
  );
}
