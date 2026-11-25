import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useState } from "react";

import { GameFilmApp } from "@/components/gamefilm/App";

export const Route = createFileRoute("/")({
  component: Index,
});

function Index() {
  // Auth and data live in the browser (tokens, camera, video). The server render
  // shows the same canvas until the client mounts, so there is no hydration flash.
  const [mounted, setMounted] = useState(false);
  useEffect(() => setMounted(true), []);

  if (!mounted) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-[#EDEDEE]">
        <span className="text-sm font-semibold text-[#8A8A8E]">GameFilm…</span>
      </div>
    );
  }
  return <GameFilmApp />;
}
