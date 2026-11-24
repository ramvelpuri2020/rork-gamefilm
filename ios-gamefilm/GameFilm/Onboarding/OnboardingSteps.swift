import SwiftUI
import PhotosUI

// MARK: - Screen 1: Hook

struct HookScreen: View {
    @Environment(OnboardingState.self) private var state
    @State private var heroIn = false

    var body: some View {
        VStack(spacing: 0) {
            // Brand row
            HStack(spacing: 8) {
                Image(systemName: "football.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Theme.accent, in: .circle)
                Text("GameFilm")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)

            Spacer(minLength: 10)

            VStack(alignment: .leading, spacing: 12) {
                (Text("Break down your game ")
                    + Text("like the pros.").foregroundStyle(Theme.accent))
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Next-gen stats from any clip — speed, routes, cuts and throws, tracked for you.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            HookHeroCard()
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .opacity(heroIn ? 1 : 0)
                .offset(y: heroIn ? 0 : 20)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                StarsRow()
                Text("4.9 · Players, coaches & parents")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.bottom, 14)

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
        .onAppear {
            Analytics.shared.screen("Hook")
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.1)) {
                heroIn = true
            }
        }
    }
}

/// App Store–style star rating row used by the hook, plan and paywall screens.
struct StarsRow: View {
    var count: Int = 5

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { index in
                Image(systemName: "star.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.accent)
            }
        }
    }
}

/// The hero: one film frame breaking down the sample clip, with the same HUD
/// chips the app shows in Telemetry — what you upload vs what GameFilm sees.
struct HookHeroCard: View {
    var body: some View {
        VStack(spacing: 12) {
            // Fill-and-crop layout that can never widen its parent.
            Color.clear
                .overlay {
                    if let image = UIImage(named: "onboarding_hero") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Theme.field.ignoresSafeArea()
                    }
                }
                .frame(height: 270)
                .clipShape(.rect(cornerRadius: 22))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .strokeBorder(Theme.accent, lineWidth: 3)
                )
                .overlay(alignment: .topLeading) {
                    Text("AI BREAKDOWN")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.75), in: .capsule)
                        .padding(10)
                }
                .overlay(alignment: .topTrailing) {
                    Text("18.4 MPH")
                        .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Theme.accent, in: .capsule)
                        .padding(10)
                }
                .overlay(alignment: .bottomLeading) {
                    Text("ROUTE DEPTH 12.4 YD")
                        .font(.system(size: 11, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.94), in: .capsule)
                        .padding(10)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text("BREAK EFF 92%")
                        .font(.system(size: 11, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.94), in: .capsule)
                        .padding(10)
                }
                .overlay {
                    // Player lock box, like the live tracker.
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .frame(width: 74, height: 112)
                        .offset(x: 56, y: -12)
                }

            HStack(spacing: 10) {
                Label("Your clip", systemImage: "video.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.secondary)
                Image(systemName: "arrow.right")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Theme.accent)
                Label("Breakdown in seconds", systemImage: "bolt.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .background(Theme.card, in: .rect(cornerRadius: 26))
        .shadow(color: .black.opacity(0.06), radius: 16, y: 6)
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
