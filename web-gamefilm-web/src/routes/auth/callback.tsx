import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useEffect, useRef } from "react";

import { useAuth } from "@/hooks/useAuth";

export const Route = createFileRoute("/auth/callback")({
  component: AuthCallback,
});

// Production sign-in redirects back here with ?code=...; the preview popup flow never hits it.
function AuthCallback() {
  const { exchangeCode } = useAuth();
  const navigate = useNavigate();
  const ran = useRef(false);

  useEffect(() => {
    if (ran.current) return;
    ran.current = true;
    const code = new URLSearchParams(window.location.search).get("code");
    if (!code) {
      navigate({ to: "/" });
      return;
    }
    void exchangeCode(code).finally(() => navigate({ to: "/" }));
  }, [exchangeCode, navigate]);

  return (
    <div className="flex min-h-screen items-center justify-center bg-[#EDEDEE]">
      <span className="text-sm font-semibold text-[#8A8A8E]">Signing in…</span>
    </div>
  );
}
