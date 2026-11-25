import { Sparkles, Target, Timer } from "lucide-react";

import { useAuth } from "@/hooks/useAuth";
import { PrimaryButton, SecondaryButton, INK, SECONDARY } from "@/components/gamefilm/ui";

/** The sign-in screen, matched to the iPhone app: orange ball circle, pitch, black Apple + white Google. */
export function SignInScreen() {
  const { signIn, isSigningIn, error, clearError } = useAuth();

  return (
    <div className="mx-auto flex min-h-screen w-full max-w-md flex-col items-center justify-center gap-6 px-6 py-12">
      <div className="flex h-20 w-20 items-center justify-center rounded-full bg-[#FF5A1F]/12">
        <div className="flex h-14 w-14 items-center justify-center rounded-full bg-[#FF5A1F]">
          <span className="text-2xl">🏈</span>
        </div>
      </div>
      <div className="text-center">
        <h1 className="text-4xl font-extrabold tracking-tight" style={{ color: INK }}>GameFilm</h1>
        <p className="mt-2 text-[15px]" style={{ color: SECONDARY }}>
          Turn any clip of your rep into an NFL-style breakdown.
        </p>
      </div>

      <div className="flex flex-wrap items-center justify-center gap-2">
        <span className="inline-flex items-center gap-1.5 rounded-full bg-white px-3 py-1.5 text-xs font-semibold shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          <Sparkles className="h-3.5 w-3.5 text-[#FF5A1F]" /> AI coach
        </span>
        <span className="inline-flex items-center gap-1.5 rounded-full bg-white px-3 py-1.5 text-xs font-semibold shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          <Timer className="h-3.5 w-3.5 text-[#FF5A1F]" /> Live MPH
        </span>
        <span className="inline-flex items-center gap-1.5 rounded-full bg-white px-3 py-1.5 text-xs font-semibold shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          <Target className="h-3.5 w-3.5 text-[#FF5A1F]" /> Route depth
        </span>
      </div>

      {error && (
        <div className="w-full rounded-2xl bg-white p-4 text-center text-sm text-[#FF3B30] shadow-[0_4px_12px_rgba(0,0,0,0.04)]">
          {error}{" "}
          <button type="button" onClick={clearError} className="font-semibold underline">
            Dismiss
          </button>
        </div>
      )}

      <div className="w-full space-y-3">
        <PrimaryButton tone="ink" disabled={isSigningIn} onClick={() => void signIn("apple")}>
          {isSigningIn ? "Signing in…" : "Continue with Apple"}
        </PrimaryButton>
        <SecondaryButton disabled={isSigningIn} onClick={() => void signIn("google")}>
          Continue with Google
        </SecondaryButton>
      </div>

      <p className="max-w-xs text-center text-xs" style={{ color: SECONDARY }}>
        Same account as the iPhone app — plays, throws and AI breakdowns sync both ways.
      </p>
    </div>
  );
}
