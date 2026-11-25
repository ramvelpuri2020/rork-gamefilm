import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";

const AUTH_URL = import.meta.env.EXPO_PUBLIC_RORK_AUTH_URL as string;
const APP_KEY = import.meta.env.EXPO_PUBLIC_RORK_APP_KEY as string;

const ACCESS_TOKEN_KEY = "rork:access_token";
const REFRESH_TOKEN_KEY = "rork:refresh_token";
const CODE_VERIFIER_KEY = "rork:pkce_verifier";

function generateCodeVerifier(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

async function generateCodeChallenge(verifier: string): Promise<string> {
  const data = new TextEncoder().encode(verifier);
  const hash = await crypto.subtle.digest("SHA-256", data);
  return btoa(String.fromCharCode(...new Uint8Array(hash)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

// A token this close to expiring is refreshed first, so a request never leaves with one about to die.
const EXPIRY_MARGIN_MS = 60_000;

interface User {
  id: string;
  email: string;
  name?: string;
  picture?: string;
}

/**
 * Decode the JWT payload to extract user info. A token that has expired, or will within a minute,
 * gives null, unless `allowExpired` asks who the stored session belongs to.
 */
function userFromToken(token: string, allowExpired = false): User | null {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;

    const base64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const payload = JSON.parse(atob(base64));

    if (!allowExpired && payload.exp && payload.exp * 1000 < Date.now() + EXPIRY_MARGIN_MS) {
      return null;
    }

    return {
      id: payload.sub,
      email: payload.email ?? "",
      name: payload.name,
      picture: payload.picture,
    };
  } catch {
    return null;
  }
}

// How long to wait before asking Rork again after a refresh that could not be answered.
const REFRESH_RETRY_MS = 30_000;

// A refresh that takes longer than this counts as not answered, so nothing waits on it forever.
const REFRESH_TIMEOUT_MS = 15_000;

let showUser: (user: User | null) => void = () => {};
let refreshInFlight: Promise<string | null> | null = null;
let retryRefreshAfter = 0;

/**
 * A valid access token for a request to the backend, refreshed first when it has expired or is
 * about to. Pass `rejected`, the token the backend just answered 401 for, to get a new one.
 * Null when signed out, or when Rork cannot be reached right now.
 */
export async function getAccessToken(rejected?: string): Promise<string | null> {
  const accessToken = localStorage.getItem(ACCESS_TOKEN_KEY);
  const usable = accessToken && accessToken !== rejected && userFromToken(accessToken);
  const token = usable ? accessToken : await refreshToken();

  if (token && rejected && userFromToken(token)?.id !== userFromToken(rejected, true)?.id) {
    return null;
  }
  return token;
}

function refreshToken(): Promise<string | null> {
  refreshInFlight ??= requestRefresh().finally(() => {
    refreshInFlight = null;
  });
  return refreshInFlight;
}

async function requestRefresh(): Promise<string | null> {
  const stored = localStorage.getItem(REFRESH_TOKEN_KEY);
  if (!stored) {
    showUser(null);
    return null;
  }
  if (Date.now() < retryRefreshAfter) {
    return null;
  }

  const response = await fetch(`${AUTH_URL}/oauth/refresh`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ app_key: APP_KEY, refresh_token: stored }),
    signal: AbortSignal.timeout(REFRESH_TIMEOUT_MS),
  }).catch(() => null);
  const body = response?.ok
    ? ((await response.json().catch(() => null)) as { access_token?: string } | null)
    : null;

  // The user signed out, or signed in again, while Rork was answering: drop the answer.
  if (localStorage.getItem(REFRESH_TOKEN_KEY) !== stored) {
    return null;
  }

  // Only a 401 says the session is over.
  if (response?.status === 401) {
    signOut();
    return null;
  }

  const access_token: unknown = body?.access_token;
  if (typeof access_token !== "string") {
    retryRefreshAfter = Date.now() + REFRESH_RETRY_MS;
    const staleToken = localStorage.getItem(ACCESS_TOKEN_KEY);
    if (staleToken) {
      showUser(userFromToken(staleToken, true));
    }
    return null;
  }

  localStorage.setItem(ACCESS_TOKEN_KEY, access_token);
  showUser(userFromToken(access_token));
  return access_token;
}

export function signOut() {
  const stored = localStorage.getItem(REFRESH_TOKEN_KEY);
  localStorage.removeItem(ACCESS_TOKEN_KEY);
  localStorage.removeItem(REFRESH_TOKEN_KEY);
  localStorage.removeItem(CODE_VERIFIER_KEY);
  showUser(null);

  if (stored) {
    fetch(`${AUTH_URL}/oauth/revoke`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ app_key: APP_KEY, refresh_token: stored }),
      keepalive: true,
    }).catch(() => {});
  }
}

interface AuthContextType {
  user: User | null;
  isLoading: boolean;
  isSigningIn: boolean;
  error: string | null;
  signIn: (provider: "google" | "apple") => Promise<void>;
  signOut: () => void;
  clearError: () => void;
  exchangeCode: (code: string) => Promise<void>;
}

const AuthContext = createContext<AuthContextType | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [isSigningIn, setIsSigningIn] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const messageListenerRef = useRef<((event: MessageEvent) => void) | null>(null);

  const clearError = useCallback(() => setError(null), []);

  useEffect(() => {
    showUser = setUser;
    void checkAuth();
    return () => {
      showUser = () => {};
    };
  }, []);

  useEffect(() => {
    return () => {
      if (messageListenerRef.current) {
        window.removeEventListener("message", messageListenerRef.current);
        messageListenerRef.current = null;
      }
    };
  }, []);

  async function checkAuth() {
    try {
      const accessToken = localStorage.getItem(ACCESS_TOKEN_KEY);
      const current = accessToken ? userFromToken(accessToken) : null;
      if (current) {
        setUser(current);
      } else {
        await refreshToken();
      }
    } finally {
      setIsLoading(false);
    }
  }

  async function exchangeCode(code: string) {
    const verifier = localStorage.getItem(CODE_VERIFIER_KEY);
    if (!verifier) {
      setError("Missing PKCE verifier — sign in again.");
      return;
    }
    localStorage.removeItem(CODE_VERIFIER_KEY);

    const response = await fetch(`${AUTH_URL}/oauth/token`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ app_key: APP_KEY, code, code_verifier: verifier }),
    });

    if (!response.ok) {
      const body = (await response.json().catch(() => ({}))) as { error?: string };
      setError(body.error || `Sign in failed (${response.status})`);
      return;
    }

    const data = (await response.json()) as { access_token: string; refresh_token: string; user: User };

    const { access_token, refresh_token, user: userData } = data;
    localStorage.setItem(ACCESS_TOKEN_KEY, access_token);
    localStorage.setItem(REFRESH_TOKEN_KEY, refresh_token);
    setUser(userData);
  }

  async function signIn(provider: "google" | "apple") {
    setIsSigningIn(true);
    setError(null);
    try {
      const verifier = generateCodeVerifier();
      const challenge = await generateCodeChallenge(verifier);
      localStorage.setItem(CODE_VERIFIER_KEY, verifier);

      const isPreview = window.parent !== window;
      const body: Record<string, unknown> = {
        app_key: APP_KEY,
        provider,
        code_challenge: challenge,
        target: "web",
        env: isPreview ? "preview" : "production",
        app_path: "web-gamefilm-web",
      };

      const response = await fetch(`${AUTH_URL}/oauth/initiate`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });

      if (!response.ok) {
        localStorage.removeItem(CODE_VERIFIER_KEY);
        const errorBody = (await response.json().catch(() => ({}))) as { error?: string };
        setError(errorBody.error || `Sign in failed (${response.status})`);
        return;
      }

      const { auth_url } = (await response.json()) as { auth_url: string };

      if (isPreview) {
        const popup = window.open(auth_url, "_blank", "width=500,height=650");
        if (!popup) {
          setError("Popup blocked — please allow popups for this site.");
          localStorage.removeItem(CODE_VERIFIER_KEY);
          return;
        }

        await new Promise<void>((resolve) => {
          const onMessage = async (event: MessageEvent) => {
            if (event.data?.type !== "rork_auth_callback") return;
            window.removeEventListener("message", onMessage);
            messageListenerRef.current = null;
            clearInterval(pollTimer);
            const code = event.data.code;
            if (code) {
              await exchangeCode(code);
            }
            resolve();
          };
          messageListenerRef.current = onMessage;
          window.addEventListener("message", onMessage);

          const pollTimer = setInterval(() => {
            if (popup.closed) {
              clearInterval(pollTimer);
              window.removeEventListener("message", onMessage);
              messageListenerRef.current = null;
              localStorage.removeItem(CODE_VERIFIER_KEY);
              resolve();
            }
          }, 500);
        });
      } else {
        window.location.href = auth_url;
      }
    } catch (err) {
      console.error("Sign in failed:", err);
      setError(err instanceof Error ? err.message : "Sign in failed");
      localStorage.removeItem(CODE_VERIFIER_KEY);
    } finally {
      setIsSigningIn(false);
    }
  }

  return (
    <AuthContext.Provider value={{ user, isLoading, isSigningIn, error, signIn, signOut, clearError, exchangeCode }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error("useAuth must be used within AuthProvider");
  }
  return context;
}
