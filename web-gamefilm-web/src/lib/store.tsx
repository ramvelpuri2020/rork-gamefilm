import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from "react";

import { useAuth } from "@/hooks/useAuth";
import { supabase } from "@/lib/supabase";
import {
  dayKey,
  newId,
  nowISO,
  playFromRow,
  playToRow,
  throwFromRow,
  throwToRow,
  emptyMetrics,
  type Play,
  type Position,
  type ThrowRecord,
  type ThrowResult,
} from "@/lib/types";

export type SyncState = "signedOut" | "offline" | "syncing" | "synced" | "failed";

interface GameFilmContextValue {
  plays: Play[];
  throws: ThrowRecord[];
  dailyReps: Record<string, number>;
  syncState: SyncState;
  syncMessage: string | null;
  lastSyncedAt: Date | null;
  repsOn: (day: Date) => number;
  savePlay: (play: Play) => void;
  addPlay: (input: { title: string; position: Position; duration: number; width: number; height: number; source: "recorded" | "uploaded" }) => Play;
  updateAI: (playID: string, result: Play["aiInsights"], score: number | null) => void;
  renamePlay: (playID: string, title: string) => void;
  deletePlay: (playID: string) => void;
  addThrow: (input: { velocityMph: number; airTime: number; distanceYds: number; arcHeightYds: number }) => ThrowRecord;
  gradeThrow: (throwID: string, result: ThrowResult) => void;
  deleteThrow: (throwID: string) => void;
  syncNow: () => void;
  videoUrlFor: (play: Play) => Promise<string | null>;
}

const GameFilmContext = createContext<GameFilmContextValue | null>(null);

const LOCAL_KEY = "gamefilm:local";
const LAST_SYNC_KEY = "gamefilm:last_sync";

interface LocalCache {
  plays: Play[];
  throws: ThrowRecord[];
  daily: Record<string, number>;
}

function loadLocal(): LocalCache {
  try {
    const raw = localStorage.getItem(LOCAL_KEY);
    if (raw) return JSON.parse(raw) as LocalCache;
  } catch {}
  return { plays: [], throws: [], daily: {} };
}

export function GameFilmProvider({ children }: { children: ReactNode }) {
  const { user } = useAuth();
  const [cache, setCache] = useState<LocalCache>(() => loadLocal());
  const [syncState, setSyncState] = useState<SyncState>("signedOut");
  const [syncMessage, setSyncMessage] = useState<string | null>(null);
  const [lastSyncedAt, setLastSyncedAt] = useState<Date | null>(null);
  const syncingRef = useRef(false);
  const cacheRef = useRef(cache);
  cacheRef.current = cache;

  useEffect(() => {
    if (!user) {
      setSyncState("signedOut");
      return;
    }
    // Online status chip, like CloudSync's NWPathMonitor.
    const updateOnline = () => {
      if (!navigator.onLine) setSyncState("offline");
    };
    window.addEventListener("online", handleOnline);
    window.addEventListener("offline", updateOnline);
    function handleOnline() {
      void syncNow();
    }
    if (!navigator.onLine) setSyncState("offline");
    void syncNow();
    return () => {
      window.removeEventListener("online", handleOnline);
      window.removeEventListener("offline", updateOnline);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [user?.id]);

  useEffect(() => {
    try {
      localStorage.setItem(LOCAL_KEY, JSON.stringify(cache));
    } catch {}
  }, [cache]);

  const persist = useCallback((next: Partial<LocalCache>) => {
    setCache((prev) => ({ ...prev, ...next }));
  }, []);

  const syncNow = useCallback(async () => {
    if (!user || syncingRef.current) return;
    if (!navigator.onLine) {
      setSyncState("offline");
      return;
    }
    syncingRef.current = true;
    setSyncState("syncing");
    try {
      const userID = user.id;
      const local = cacheRef.current;

      // Push dirty plays (newest wins is enforced by updated_at on pull).
      const dirtyPlays = local.plays.filter((p) => p.needsUpload && !p.deleted);
      if (dirtyPlays.length > 0) {
        const { error } = await supabase
          .from("plays")
          .upsert(dirtyPlays.map((p) => playToRow(p, userID)));
        if (error) throw error;
      }

      // Push dirty throws.
      const dirtyThrows = local.throws.filter((t) => t.needsUpload && !t.deleted);
      if (dirtyThrows.length > 0) {
        const { error } = await supabase
          .from("throws")
          .upsert(dirtyThrows.map((t) => throwToRow(t, userID)));
        if (error) throw error;
      }

      // Push tombstones.
      const deletedPlays = local.plays.filter((p) => p.deleted && p.needsUpload);
      if (deletedPlays.length > 0) {
        await supabase
          .from("plays")
          .upsert(deletedPlays.map((p) => playToRow(p, userID)));
        const paths = deletedPlays.map((p) => `${userID}/${p.videoFileName ?? `${p.id}.mp4`}`);
        await supabase.storage.from("clips").remove(paths);
      }
      const deletedThrows = local.throws.filter((t) => t.deleted && t.needsUpload);
      if (deletedThrows.length > 0) {
        await supabase
          .from("throws")
          .upsert(deletedThrows.map((t) => throwToRow(t, userID)));
      }

      // Daily progress up (a rep is a play or a throw that day).
      const touchedDays = new Set<string>();
      for (const p of local.plays) if (!p.deleted) touchedDays.add(dayKey(new Date(p.date)));
      for (const t of local.throws) if (!t.deleted) touchedDays.add(dayKey(new Date(t.date)));
      const dailyRows = [...touchedDays].map((day) => {
        const reps =
          local.plays.filter((p) => !p.deleted && dayKey(new Date(p.date)) === day).length +
          local.throws.filter((t) => !t.deleted && dayKey(new Date(t.date)) === day).length;
        return { user_id: userID, day, reps, updated_at: nowISO() };
      });
      if (dailyRows.length > 0) {
        const { error } = await supabase.from("daily_progress").upsert(dailyRows);
        if (error) throw error;
      }

      // Pull everything of the user's (small tables; full pull keeps it simple and correct).
      const [playsRes, throwsRes, dailyRes] = await Promise.all([
        supabase.from("plays").select("*").eq("user_id", userID).order("updated_at"),
        supabase.from("throws").select("*").eq("user_id", userID).order("updated_at"),
        supabase.from("daily_progress").select("*").eq("user_id", userID),
      ]);
      if (playsRes.error || throwsRes.error || dailyRes.error) throw playsRes.error ?? throwsRes.error ?? dailyRes.error;

      const remotePlays = (playsRes.data ?? []).map(playFromRow);
      const remoteThrows = (throwsRes.data ?? []).map(throwFromRow);
      const remoteDaily: Record<string, number> = {};
      for (const row of dailyRes.data ?? []) remoteDaily[row.day] = row.reps;

      // Newest wins: a dirty local edit keeps beating an older remote row.
      const mergedPlays = new Map<string, Play>();
      for (const p of remotePlays) {
        if (p.deleted) {
          mergedPlays.delete(p.id);
          continue;
        }
        const localP = local.plays.find((l) => l.id === p.id);
        if (localP && localP.needsUpload && !localP.deleted && localP.updatedAt > p.updatedAt) {
          mergedPlays.set(p.id, localP);
        } else {
          mergedPlays.set(p.id, p);
        }
      }
      for (const l of local.plays) {
        if (l.needsUpload && !l.deleted && !mergedPlays.has(l.id)) mergedPlays.set(l.id, l);
      }
      const mergedThrows = new Map<string, ThrowRecord>();
      for (const t of remoteThrows) {
        if (t.deleted) {
          mergedThrows.delete(t.id);
          continue;
        }
        const localT = local.throws.find((l) => l.id === t.id);
        if (localT && localT.needsUpload && !localT.deleted && localT.updatedAt > t.updatedAt) {
          mergedThrows.set(t.id, localT);
        } else {
          mergedThrows.set(t.id, t);
        }
      }
      for (const l of local.throws) {
        if (l.needsUpload && !l.deleted && !mergedThrows.has(l.id)) mergedThrows.set(l.id, l);
      }

      const clearedPlays = mergedPlays.size > 0 ? [...mergedPlays.values()].map((p) => ({ ...p, needsUpload: false })) : [];
      const clearedThrows = mergedThrows.size > 0 ? [...mergedThrows.values()].map((t) => ({ ...t, needsUpload: false })) : [];
      // Keep tombstoned-but-unsynced rows so the delete still lands next pass.
      const pendingTombstones = [...local.plays.filter((p) => p.deleted && p.needsUpload), ...local.throws.filter((t) => t.deleted && t.needsUpload)];
      persist({
        plays: [...clearedPlays, ...pendingTombstones.filter((p): p is Play => "title" in p)],
        throws: [...clearedThrows, ...pendingTombstones.filter((p): p is ThrowRecord => "number" in p)],
        daily: remoteDaily,
      });

      const now = new Date();
      localStorage.setItem(LAST_SYNC_KEY, now.toISOString());
      setLastSyncedAt(now);
      setSyncState("synced");
      setSyncMessage(null);
    } catch (err) {
      setSyncState("failed");
      setSyncMessage(err instanceof Error ? err.message : "Will retry");
    } finally {
      syncingRef.current = false;
    }
  }, [user, persist]);

  // ---- Actions (local-first: save now, sync in the background) ----

  const addPlay: GameFilmContextValue["addPlay"] = useCallback(
    (input) => {
      const play: Play = {
        id: newId(),
        title: input.title,
        position: input.position,
        date: nowISO(),
        source: input.source,
        videoFileName: null,
        videoUploaded: false,
        duration: input.duration,
        frameWidth: input.width,
        frameHeight: input.height,
        yardsAcross: 25,
        downfieldSign: 1,
        samples: [],
        metrics: emptyMetrics(),
        insights: [],
        aiInsights: null,
        aiScore: null,
        updatedAt: nowISO(),
        needsUpload: true,
        deleted: false,
      };
      setCache((prev) => ({ ...prev, plays: [play, ...prev.plays] }));
      return play;
    },
    [],
  );

  const savePlay: GameFilmContextValue["savePlay"] = useCallback((play) => {
    const updated = { ...play, updatedAt: nowISO(), needsUpload: true };
    setCache((prev) => ({ ...prev, plays: prev.plays.map((p) => (p.id === play.id ? updated : p)) }));
    void syncNow();
  }, [syncNow]);

  const updateAI: GameFilmContextValue["updateAI"] = useCallback((playID, result, score) => {
    setCache((prev) => ({
      ...prev,
      plays: prev.plays.map((p) =>
        p.id === playID ? { ...p, aiInsights: result, aiScore: score, updatedAt: nowISO(), needsUpload: true } : p,
      ),
    }));
    void syncNow();
  }, [syncNow]);

  const renamePlay: GameFilmContextValue["renamePlay"] = useCallback((playID, title) => {
    setCache((prev) => ({
      ...prev,
      plays: prev.plays.map((p) => (p.id === playID ? { ...p, title, updatedAt: nowISO(), needsUpload: true } : p)),
    }));
    void syncNow();
  }, [syncNow]);

  const deletePlay: GameFilmContextValue["deletePlay"] = useCallback((playID) => {
    setCache((prev) => ({
      ...prev,
      plays: prev.plays.map((p) => (p.id === playID ? { ...p, deleted: true, needsUpload: true } : p)),
    }));
    void syncNow();
  }, [syncNow]);

  const addThrow: GameFilmContextValue["addThrow"] = useCallback((input) => {
    const record: ThrowRecord = {
      id: newId(),
      number: 0,
      date: nowISO(),
      velocityMph: input.velocityMph,
      airTime: input.airTime,
      distanceYds: input.distanceYds,
      arcHeightYds: input.arcHeightYds,
      result: "pending",
      updatedAt: nowISO(),
      needsUpload: true,
      deleted: false,
    };
    setCache((prev) => {
      const number = prev.throws.filter((t) => !t.deleted).length + 1;
      const withNumber = { ...record, number };
      return { ...prev, throws: [withNumber, ...prev.throws] };
    });
    return record;
  }, []);

  const gradeThrow: GameFilmContextValue["gradeThrow"] = useCallback((throwID, result) => {
    setCache((prev) => ({
      ...prev,
      throws: prev.throws.map((t) => (t.id === throwID ? { ...t, result, updatedAt: nowISO(), needsUpload: true } : t)),
    }));
    void syncNow();
  }, [syncNow]);

  const deleteThrow: GameFilmContextValue["deleteThrow"] = useCallback((throwID) => {
    setCache((prev) => ({
      ...prev,
      throws: prev.throws.map((t) => (t.id === throwID ? { ...t, deleted: true, needsUpload: true } : t)),
    }));
    void syncNow();
  }, [syncNow]);

  const repsOn: GameFilmContextValue["repsOn"] = useCallback(
    (day: number | Date) => {
      const key = dayKey(day instanceof Date ? day : new Date(day));
      const plays = cache.plays.filter((p) => !p.deleted && dayKey(new Date(p.date)) === key).length;
      const throws = cache.throws.filter((t) => !t.deleted && dayKey(new Date(t.date)) === key).length;
      return Math.max(plays + throws, cache.daily[key] ?? 0);
    },
    [cache],
  );

  const signedURLCache = useRef(new Map<string, { url: string; exp: number }>());

  const videoUrlFor: GameFilmContextValue["videoUrlFor"] = useCallback(
    async (play: Play) => {
      if (!user || !play.videoUploaded || !play.videoFileName) return null;
      const path = `${user.id}/${play.videoFileName}`;
      const cached = signedURLCache.current.get(path);
      if (cached && cached.exp > Date.now() + 60_000) return cached.url;
      const { data, error } = await supabase.storage.from("clips").createSignedUrl(path, 3600);
      if (error || !data) return null;
      signedURLCache.current.set(path, { url: data.signedUrl, exp: Date.now() + 3600_000 });
      return data.signedUrl;
    },
    [user],
  );

  const value = useMemo<GameFilmContextValue>(
    () => ({
      plays: cache.plays.filter((p) => !p.deleted).sort((a, b) => b.date.localeCompare(a.date)),
      throws: cache.throws.filter((t) => !t.deleted).sort((a, b) => b.date.localeCompare(a.date)),
      dailyReps: cache.daily,
      syncState,
      syncMessage,
      lastSyncedAt,
      repsOn,
      savePlay,
      addPlay,
      updateAI,
      renamePlay,
      deletePlay,
      addThrow,
      gradeThrow,
      deleteThrow,
      syncNow: () => void syncNow(),
      videoUrlFor,
    }),
    [cache, syncState, syncMessage, lastSyncedAt, repsOn, savePlay, addPlay, updateAI, renamePlay, deletePlay, addThrow, gradeThrow, deleteThrow, syncNow, videoUrlFor],
  );

  return <GameFilmContext.Provider value={value}>{children}</GameFilmContext.Provider>;
}

export function useGameFilm() {
  const ctx = useContext(GameFilmContext);
  if (!ctx) throw new Error("useGameFilm must be used within GameFilmProvider");
  return ctx;
}

/** Marks a play's video as uploaded in the store after a direct storage upload. */
export function useVideoUploader() {
  const { user } = useAuth();
  return useCallback(
    async (play: Play, file: Blob, mime: string): Promise<boolean> => {
      if (!user) return false;
      const ext = mime.includes("webm") ? "webm" : "mp4";
      const fileName = `${play.id}.${ext}`;
      const { error } = await supabase.storage
        .from("clips")
        .upload(`${user.id}/${fileName}`, file, { contentType: mime, upsert: true });
      return !error;
    },
    [user],
  );
}
