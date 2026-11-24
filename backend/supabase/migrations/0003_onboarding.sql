-- Additive onboarding migration: answers, free-analysis limit, analytics events.
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS onboarding jsonb,
  ADD COLUMN IF NOT EXISTS free_analysis_used boolean NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS onboarding_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id text REFERENCES profiles (id) ON DELETE CASCADE,
  anon_id text,
  screen text NOT NULL,
  event text NOT NULL,
  answer text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE onboarding_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "onboarding_events_insert"
  ON onboarding_events FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);
