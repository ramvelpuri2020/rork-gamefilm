import Foundation
import Observation
import PostgREST
import Supabase

/// Lightweight product analytics for the onboarding funnel.
/// Every event lands in the `onboarding_events` table; insert-only, works signed out.
@Observable
final class Analytics {
    static let shared = Analytics()

    private static let anonIDKey = "onboarding_anon_id"

    var anonID: String {
        if let stored = UserDefaults.standard.string(forKey: Self.anonIDKey) { return stored }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: Self.anonIDKey)
        return fresh
    }

    func screen(_ name: String) {
        track(event: "screen_view", screen: name, answer: nil)
    }

    func answer(_ screen: String, _ value: String) {
        track(event: "answer", screen: screen, answer: value)
    }

    func track(event: String, screen: String, answer: String?) {
        let row = OnboardingEventRow(
            anonID: anonID,
            userID: AuthManager.shared.user?.id,
            screen: screen,
            event: event,
            answer: answer
        )
        Task.detached {
            _ = try? await supabase.from("onboarding_events").insert(row).execute()
        }
    }
}

nonisolated struct OnboardingEventRow: Codable, Sendable {
    var anonID: String
    var userID: String?
    var screen: String
    var event: String
    var answer: String?

    enum CodingKeys: String, CodingKey {
        case anonID = "anon_id"
        case userID = "user_id"
        case screen, event, answer
    }
}
