-- Private clip storage.
INSERT INTO storage.buckets (id, name, public)
VALUES ('clips', 'clips', false)
ON CONFLICT (id) DO NOTHING;

CREATE POLICY "clips_owner" ON storage.objects FOR ALL
  USING (bucket_id = 'clips' AND (storage.foldername(name))[1] = user_id())
  WITH CHECK (bucket_id = 'clips' AND (storage.foldername(name))[1] = user_id());
