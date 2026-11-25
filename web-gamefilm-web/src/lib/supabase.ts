import { createClient } from "@supabase/supabase-js";

import { getAccessToken } from "@/hooks/useAuth";

// The same backend the iPhone app uses: every table, storage bucket and Edge Function is shared.
export const supabase = createClient(
  import.meta.env.EXPO_PUBLIC_SUPABASE_URL as string,
  import.meta.env.EXPO_PUBLIC_SUPABASE_ANON_KEY as string,
  {
    // Every request carries the Rork Auth token, so user_id() RLS applies exactly as on iOS.
    accessToken: async () => await getAccessToken(),
  },
);

export const AI_FUNCTION_URL = `${import.meta.env.EXPO_PUBLIC_SUPABASE_URL as string}/functions/v1/ai-insights`;
