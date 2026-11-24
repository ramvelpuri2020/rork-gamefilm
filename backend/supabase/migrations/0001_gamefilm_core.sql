-- Core GameFilm schema (Rork Auth mode: RLS uses user_id(), never auth.uid()).
CREATE TABLE IF NOT EXISTS profiles (
  id text PRIMARY KEY,
  email text,
  name text,
  avatar_url text,
  position text,
  yards_across double precision,
  downfield_right boolean,
  calibration_confirmed boolean NOT NULL DEFAULT false,
  daily_goal integer NOT NULL DEFAULT 5,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "profiles_owner" ON profiles FOR ALL
  USING (id = user_id()) WITH CHECK (id = user_id());

CREATE TABLE IF NOT EXISTS plays (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id text NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
  title text NOT NULL,
  position text NOT NULL,
  played_at timestamptz NOT NULL DEFAULT now(),
  source text NOT NULL DEFAULT 'upload',
  video_file_name text,
  video_uploaded boolean NOT NULL DEFAULT false,
  duration double precision NOT NULL DEFAULT 0,
  frame_width double precision NOT NULL DEFAULT 0,
  frame_height double precision NOT NULL DEFAULT 0,
  yards_across double precision,
  downfield_sign integer NOT NULL DEFAULT 1,
  samples jsonb NOT NULL DEFAULT '[]'::jsonb,
  metrics jsonb NOT NULL DEFAULT '{}'::jsonb,
  insights jsonb NOT NULL DEFAULT '[]'::jsonb,
  deleted boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE plays ENABLE ROW LEVEL SECURITY;
CREATE POLICY "plays_owner" ON plays FOR ALL
  USING (user_id = user_id()) WITH CHECK (user_id = user_id());
CREATE INDEX IF NOT EXISTS plays_user_updated_idx ON plays (user_id, updated_at);

CREATE TABLE IF NOT EXISTS throws (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id text NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
  number integer NOT NULL,
  thrown_at timestamptz NOT NULL DEFAULT now(),
  velocity_mph double precision NOT NULL DEFAULT 0,
  air_time double precision NOT NULL DEFAULT 0,
  distance_yds double precision NOT NULL DEFAULT 0,
  arc_height_yds double precision NOT NULL DEFAULT 0,
  result text NOT NULL DEFAULT 'pending',
  deleted boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE throws ENABLE ROW LEVEL SECURITY;
CREATE POLICY "throws_owner" ON throws FOR ALL
  USING (user_id = user_id()) WITH CHECK (user_id = user_id());
CREATE INDEX IF NOT EXISTS throws_user_updated_idx ON throws (user_id, updated_at);

CREATE TABLE IF NOT EXISTS daily_progress (
  user_id text NOT NULL REFERENCES profiles (id) ON DELETE CASCADE,
  day date NOT NULL,
  reps integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, day)
);

ALTER TABLE daily_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY "daily_progress_owner" ON daily_progress FOR ALL
  USING (user_id = user_id()) WITH CHECK (user_id = user_id());
