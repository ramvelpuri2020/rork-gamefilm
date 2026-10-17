import Foundation
import Supabase

/// Shared Supabase client. Requests carry the Rork Auth JWT when a user is signed in.
let supabase = SupabaseClient(
    supabaseURL: URL(string: Config.EXPO_PUBLIC_SUPABASE_URL) ?? URL(fileURLWithPath: "/"),
    supabaseKey: Config.EXPO_PUBLIC_SUPABASE_ANON_KEY,
    options: .init(
        auth: .init(
            accessToken: {
                AuthManager.shared.getAccessToken()
            }
        )
    )
)
