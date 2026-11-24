import SwiftUI
import PhotosUI

// MARK: - Screen 1: Hook

struct HookScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 14) {
                Text("Break down your game like the pros.")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Next-gen stats from any clip. Speed, routes, cuts and throws — tracked for you.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)

            BeforeAfterCard()
                .padding(24)

            Spacer(minLength: 0)

            Button {
                Haptics.light()
                Analytics.shared.track(event: "tap", screen: "Hook", answer: "get_started")
                state.advance()
            } label: {
                Text("Get Started")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .onAppear { Analytics.shared.screen("Hook") }
    }
}

/// Placeholder before/after the user can swap: raw frame on the left, breakdown on the right.
struct BeforeAfterCard: View {
    var body: some View {
        HStack(spacing: 10) {
            panel(label: "Your clip", imageName: "onboarding_before")
            Image(systemName: "arrow.right")
                .font(.headline.weight(.bold))
                .foregroundStyle(Theme.secondary)
            panel(label: "GameFilm breakdown", imageName: "onboarding_after", highlighted: true)
        }
    }

    private func panel(label: String, imageName: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 8) {
            Group {
                if let image = UIImage(named: imageName) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Theme.field
                }
            }
            .frame(height: 210)
            .frame(maxWidth: .infinity)
            .clipShape(.rect(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(highlighted ? Theme.accent : Theme.hairline, lineWidth: highlighted ? 3 : 1)
            )
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(highlighted ? Theme.accent : Theme.secondary)
        }
    }
}

// MARK: - Choice screen machinery

/// A big, chunky selection card — the Duolingo-style tap target.
struct ChoiceCard: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                        .frame(width: 34)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.secondary.opacity(0.4))
            }
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(isSelected ? Theme.accent : .clear, lineWidth: 2.5)
            )
            .shadow(color: isSelected ? Theme.accent.opacity(0.18) : .black.opacity(0.04), radius: isSelected ? 10 : 6, y: 4)
            .scaleEffect(isSelected ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Bottom-pinned primary CTA used by every question screen.
struct StepFooterButton<Label: View>: View {
    @ViewBuilder let label: Label
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: { label }
        .buttonStyle(PrimaryButtonStyle(tint: enabled ? Theme.accent : Theme.secondary.opacity(0.4)))
        .disabled(!enabled)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Screen 2: Role

struct RoleScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "Who's using GameFilm?", subtitle: "This shapes everything you see next.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(OnboardingRole.allCases) { role in
                            ChoiceCard(
                                title: role.rawValue,
                                symbol: role.symbol,
                                isSelected: state.role == role
                            ) {
                                state.role = role
                                Analytics.shared.answer("Role", role.rawValue)
                                if state.position != nil { state.advance() }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: state.role != nil) {
                    Analytics.shared.answer("Role", state.role?.rawValue ?? "")
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 3: Position

struct PositionScreen: View {
    @Environment(OnboardingState.self) private var state

    private var subtitle: String {
        switch state.role {
        case .coach, .parent, .scout: "The position you focus on."
        case .player: "Where do you line up?"
        case nil: "Pick a position."
        }
    }

    var body: some View {
        StepChrome(title: "What's your position?", subtitle: subtitle) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(OnboardingPosition.allCases) { position in
                            ChoiceCard(
                                title: position.rawValue,
                                subtitle: position.fullName,
                                isSelected: state.position == position
                            ) {
                                state.position = position
                                Analytics.shared.answer("Position", position.rawValue)
                                if state.role != nil { state.advance() }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: state.position != nil) {
                    Analytics.shared.answer("Position", state.position?.rawValue ?? "")
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 4: Level

struct LevelScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "What level do you play at?", subtitle: "Competition changes what \"good\" looks like.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(OnboardingLevel.allCases) { level in
                            ChoiceCard(title: level.rawValue, isSelected: state.level == level) {
                                state.level = level
                                Analytics.shared.answer("Level", level.rawValue)
                                if state.goal != nil { state.advance() }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: state.level != nil) {
                    Analytics.shared.answer("Level", state.level?.rawValue ?? "")
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 5: Main goal

struct GoalScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "What's the main goal?", subtitle: "Your plan and drills build around this.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(OnboardingGoal.allCases) { goal in
                            ChoiceCard(title: goal.rawValue, isSelected: state.goal == goal) {
                                state.goal = goal
                                Analytics.shared.answer("Goal", goal.rawValue)
                                if !state.struggles.isEmpty { state.advance() }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: state.goal != nil) {
                    Analytics.shared.answer("Goal", state.goal?.rawValue ?? "")
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 6: Struggles (multi-select, up to 3)

struct StrugglesScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "What's holding you back?", subtitle: "Pick up to 3 — be honest, this is your film room.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(OnboardingStruggle.allCases) { struggle in
                            ChoiceCard(
                                title: struggle.rawValue,
                                isSelected: state.struggles.contains(struggle)
                            ) {
                                state.toggleStruggle(struggle)
                                Analytics.shared.answer("Struggles", struggle.rawValue)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: !state.struggles.isEmpty) {
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 7: Review habit

struct ReviewHabitScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "How do you review film now?", subtitle: "No wrong answers — we start from where you are.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(ReviewHabit.allCases) { habit in
                            ChoiceCard(title: habit.rawValue, isSelected: state.reviewHabit == habit) {
                                state.reviewHabit = habit
                                Analytics.shared.answer("ReviewNow", habit.rawValue)
                                state.advance()
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: state.reviewHabit != nil) {
                    Analytics.shared.answer("ReviewNow", state.reviewHabit?.rawValue ?? "")
                    state.advance()
                }
            }
        }
    }
}

// MARK: - Screen 8: Social proof (flag-gated)

struct SocialProofScreen: View {
    @Environment(OnboardingState.self) private var state

    var body: some View {
        StepChrome(title: "You're in good company", subtitle: "Players and coaches break down film with GameFilm every week.") {
            VStack(spacing: 0) {
                ScrollView {
                    // Placeholder content behind the flag. Never ship a fake testimonial:
                    // this screen is skipped entirely while OnboardingFlags.socialProofEnabled is false.
                    VStack(spacing: 12) {
                        EmptyCard(symbol: "quote.opening", title: "Real stories coming soon", message: "We only show results from real GameFilm users. This space is reserved for them.")
                            .padding(.horizontal, 24)
                    }
                }
                StepFooterButton(label: { Text("Continue").frame(maxWidth: .infinity) }, enabled: true) {
                    state.advance()
                }
            }
        }
    }
}
