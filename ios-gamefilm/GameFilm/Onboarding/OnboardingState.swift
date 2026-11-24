import Foundation
import Observation

nonisolated enum OnboardingRole: String, CaseIterable, Codable, Identifiable {
    case player = "Player"
    case coach = "Coach"
    case parent = "Parent"
    case scout = "Scout"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .player: "figure.run"
        case .coach: "clipboard"
        case .parent: "person.2"
        case .scout: "binoculars"
        }
    }
}

nonisolated enum OnboardingPosition: String, CaseIterable, Codable, Identifiable {
    case qb = "QB", wr = "WR", rb = "RB", te = "TE", ol = "OL", dl = "DL", lb = "LB", db = "DB", kp = "K/P"

    var id: String { rawValue }

    var fullName: String {
        switch self {
        case .qb: "Quarterback"
        case .wr: "Wide Receiver"
        case .rb: "Running Back"
        case .te: "Tight End"
        case .ol: "Offensive Line"
        case .dl: "Defensive Line"
        case .lb: "Linebacker"
        case .db: "Defensive Back"
        case .kp: "Kicker / Punter"
        }
    }
}

nonisolated enum OnboardingLevel: String, CaseIterable, Codable, Identifiable {
    case youth = "Youth", jv = "JV", varsity = "Varsity", college = "College", rec = "Rec League"
    var id: String { rawValue }
}

nonisolated enum OnboardingGoal: String, CaseIterable, Codable, Identifiable {
    case recruited = "Get recruited"
    case better = "Get better"
    case win = "Win more games"
    case scout = "Scout opponents"
    var id: String { rawValue }
}

nonisolated enum ReviewHabit: String, CaseIterable, Codable, Identifiable {
    case never = "I don't"
    case coach = "My coach does it"
    case hudl = "Hudl or similar"
    case myself = "I watch it myself"
    var id: String { rawValue }
}

nonisolated enum OnboardingStruggle: String, CaseIterable, Codable, Identifiable {
    case defenses = "Reading defenses"
    case routes = "Route running"
    case tackling = "Tackling"
    case footwork = "Footwork"
    case decisions = "Decision making"
    case unknown = "I don't know what I'm doing wrong."
    var id: String { rawValue }
}

/// Feature flags for onboarding content. Social proof ships hidden until real
/// testimonials exist — the screen is skipped entirely while this is off.
nonisolated enum OnboardingFlags {
    static let socialProofEnabled = false
}

/// Every answer in one place, persisted so quitting mid-flow resumes where you left off.
@Observable
final class OnboardingState {
    private static let storageKey = "onboarding_state_v1"

    var role: OnboardingRole?
    var position: OnboardingPosition?
    var level: OnboardingLevel?
    var goal: OnboardingGoal?
    var struggles: [OnboardingStruggle] = []
    var reviewHabit: ReviewHabit?
    var stepIndex: Int = 0
    var completed = false

    init() { load() }

    /// Moves forward, skipping screens that are switched off by flags.
    func advance() {
        repeat {
            stepIndex += 1
        } while stepIndex == Self.socialProofIndex && !OnboardingFlags.socialProofEnabled
        save()
    }

    /// Social proof sits at index 7; the flag decides whether it renders.
    static let socialProofIndex = 7

    func back() {
        stepIndex = max(0, stepIndex - 1)
        // Never land on a flag-disabled screen when going back either.
        if stepIndex == OnboardingState.socialProofIndex && !OnboardingFlags.socialProofEnabled {
            stepIndex -= 1
        }
        save()
    }

    func toggleStruggle(_ struggle: OnboardingStruggle) {
        if struggles.contains(struggle) {
            struggles.removeAll { $0 == struggle }
        } else if struggles.count < 3 {
            struggles.append(struggle)
        }
    }

    func reset() {
        role = nil
        position = nil
        level = nil
        goal = nil
        struggles = []
        reviewHabit = nil
        stepIndex = 0
        completed = false
        save()
    }

    // MARK: Persistence

    private nonisolated struct Snapshot: Codable {
        var role, position, level, goal, reviewHabit: String?
        var struggles: [String]
        var stepIndex: Int
        var completed: Bool
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        role = snap.role.flatMap(OnboardingRole.init(rawValue:))
        position = snap.position.flatMap(OnboardingPosition.init(rawValue:))
        level = snap.level.flatMap(OnboardingLevel.init(rawValue:))
        goal = snap.goal.flatMap(OnboardingGoal.init(rawValue:))
        struggles = snap.struggles.compactMap(OnboardingStruggle.init(rawValue:))
        reviewHabit = snap.reviewHabit.flatMap(ReviewHabit.init(rawValue:))
        stepIndex = snap.stepIndex
        completed = snap.completed
    }

    func save() {
        let snap = Snapshot(
            role: role?.rawValue,
            position: position?.rawValue,
            level: level?.rawValue,
            goal: goal?.rawValue,
            reviewHabit: reviewHabit?.rawValue,
            struggles: struggles.map(\.rawValue),
            stepIndex: stepIndex,
            completed: completed
        )
        UserDefaults.standard.set(try? JSONEncoder().encode(snap), forKey: Self.storageKey)
    }
}
