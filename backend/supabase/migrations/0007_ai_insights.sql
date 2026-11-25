-- AI insight jobs: one row per AI breakdown request (additive, Rork Auth mode).
CREATE TABLE IF NOT EXISTS ai_insight_jobs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id text NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
  play_id uuid NOT NULL REFERENCES plays (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'processing', 'done', 'failed')),
  result jsonb,
  error text,
  prompt_tokens integer,
  completion_tokens integer,
  cost_estimate_usd double precision,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE ai_insight_jobs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "ai_insight_jobs_owner" ON ai_insight_jobs FOR ALL
  USING (user_id = user_id()) WITH CHECK (user_id = user_id());
CREATE INDEX IF NOT EXISTS ai_insight_jobs_user_created_idx ON ai_insight_jobs (user_id, created_at);

-- AI score + full AI insight payload on the play itself, so Progress can chart
-- the score and the analysis screen renders offline-first.
ALTER TABLE plays ADD COLUMN IF NOT EXISTS ai_insights jsonb;
ALTER TABLE plays ADD COLUMN IF NOT EXISTS ai_score integer;
