// App-side models, mirroring the iPhone app's Play/ThrowRecord and the Supabase row wire format.

export type Position = "QB" | "WR" | "RB" | "DB";
export const POSITIONS: Position[] = ["QB", "WR", "RB", "DB"];

export type PlaySource = "recorded" | "uploaded" | "sample";

export interface TelemetrySample {
  t: number;
  x: number;
  y: number;
}

export interface PlayMetrics {
  topSpeedMph: number;
  topSpeedTime: number;
  routeDepthYds: number;
  breakTime: number | null;
  breakDuration: number | null;
  drift: number;
  distanceYds: number;
  score: number;
  headline: string;
}

export const emptyMetrics = (): PlayMetrics => ({
  topSpeedMph: 0,
  topSpeedTime: 0,
  routeDepthYds: 0,
  breakTime: null,
  breakDuration: null,
  drift: 0,
  distanceYds: 0,
  score: 0,
  headline: "No movement tracked",
});

export interface Insight {
  kind: string;
  text: string;
  time: number;
}

export interface AIIssue {
  title: string;
  detail: string;
  timestamp_seconds: number | null;
}

export interface AIDrill {
  name: string;
  why: string;
}

export interface AIInsightResult {
  summary: string;
  strengths: string[];
  issues: AIIssue[];
  drills: AIDrill[];
  score: number;
}

export interface Play {
  id: string;
  title: string;
  position: Position;
  date: string;
  source: PlaySource;
  videoFileName: string | null;
  videoUploaded: boolean;
  duration: number;
  frameWidth: number;
  frameHeight: number;
  yardsAcross: number;
  downfieldSign: number;
  samples: TelemetrySample[];
  metrics: PlayMetrics;
  insights: Insight[];
  aiInsights: AIInsightResult | null;
  aiScore: number | null;
  updatedAt: string;
  needsUpload: boolean;
  deleted: boolean;
}

export type ThrowResult = "pending" | "complete" | "incomplete";

export interface ThrowRecord {
  id: string;
  number: number;
  date: string;
  velocityMph: number;
  airTime: number;
  distanceYds: number;
  arcHeightYds: number;
  result: ThrowResult;
  updatedAt: string;
  needsUpload: boolean;
  deleted: boolean;
}

export function newId(): string {
  return crypto.randomUUID();
}

export function nowISO(): string {
  return new Date().toISOString();
}

export function dayKey(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

// ---- Row mapping (snake_case on the wire, like the iPhone app's CloudRows) ----

export interface PlayRow {
  id: string;
  user_id: string;
  title: string;
  position: string;
  played_at: string;
  source: string;
  video_file_name: string | null;
  video_uploaded: boolean;
  duration: number;
  frame_width: number;
  frame_height: number;
  yards_across: number;
  downfield_sign: number;
  samples: TelemetrySample[];
  metrics: PlayMetrics;
  insights: Insight[];
  ai_insights: AIInsightResult | null;
  ai_score: number | null;
  deleted: boolean;
  updated_at: string;
}

export function playToRow(play: Play, userId: string): PlayRow {
  return {
    id: play.id,
    user_id: userId,
    title: play.title,
    position: play.position,
    played_at: play.date,
    source: play.source,
    video_file_name: play.videoFileName,
    video_uploaded: play.videoUploaded,
    duration: play.duration,
    frame_width: play.frameWidth,
    frame_height: play.frameHeight,
    yards_across: play.yardsAcross,
    downfield_sign: play.downfieldSign,
    samples: play.samples,
    metrics: play.metrics,
    insights: play.insights,
    ai_insights: play.aiInsights,
    ai_score: play.aiScore,
    deleted: play.deleted,
    updated_at: play.updatedAt,
  };
}

export function playFromRow(row: PlayRow): Play {
  return {
    id: row.id,
    title: row.title,
    position: (POSITIONS.includes(row.position as Position) ? row.position : "WR") as Position,
    date: row.played_at,
    source: (row.source as PlaySource) ?? "recorded",
    videoFileName: row.video_file_name,
    videoUploaded: row.video_uploaded,
    duration: row.duration,
    frameWidth: row.frame_width,
    frameHeight: row.frame_height,
    yardsAcross: row.yards_across,
    downfieldSign: row.downfield_sign,
    samples: row.samples ?? [],
    metrics: { ...emptyMetrics(), ...row.metrics },
    insights: row.insights ?? [],
    aiInsights: row.ai_insights,
    aiScore: row.ai_score,
    updatedAt: row.updated_at,
    needsUpload: false,
    deleted: row.deleted,
  };
}

export interface ThrowRow {
  id: string;
  user_id: string;
  number: number;
  thrown_at: string;
  velocity_mph: number;
  air_time: number;
  distance_yds: number;
  arc_height_yds: number;
  result: string;
  deleted: boolean;
  updated_at: string;
}

export function throwToRow(record: ThrowRecord, userId: string): ThrowRow {
  return {
    id: record.id,
    user_id: userId,
    number: record.number,
    thrown_at: record.date,
    velocity_mph: record.velocityMph,
    air_time: record.airTime,
    distance_yds: record.distanceYds,
    arc_height_yds: record.arcHeightYds,
    result: record.result,
    deleted: record.deleted,
    updated_at: record.updatedAt,
  };
}

export function throwFromRow(row: ThrowRow): ThrowRecord {
  return {
    id: row.id,
    number: row.number,
    date: row.thrown_at,
    velocityMph: row.velocity_mph,
    airTime: row.air_time,
    distanceYds: row.distance_yds,
    arcHeightYds: row.arc_height_yds,
    result: (row.result as ThrowResult) ?? "pending",
    updatedAt: row.updated_at,
    needsUpload: false,
    deleted: row.deleted,
  };
}

export interface DailyProgressRow {
  user_id: string;
  day: string;
  reps: number;
  updated_at: string;
}
