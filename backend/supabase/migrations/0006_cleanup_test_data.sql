-- Remove curl test rows and the diagnostic insert policy added while
-- verifying grants; 0003's original policy already allows anon inserts.
drop policy if exists onboarding_events_insert_any on public.onboarding_events;
delete from onboarding_events where anon_id = 'curl-test';
