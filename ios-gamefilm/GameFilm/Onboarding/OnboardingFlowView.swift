import SwiftUI

/// The 12-screen onboarding flow: one question per screen, chunky selections,
/// light haptics, progress bar and analytics on every view and answer.
struct OnboardingFlowView: View {
    var onFinish: () -> Void
    @State private var state = OnboardingState()
    @State private var slideDirection = 1
    @State private var showPaywall = false

    var body: some View {
        content
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: state.stepIndex)
            .preferredColorScheme(.light)
            .environment(state)
            .environment(\.requestPaywall, { showPaywall = true })
            .fullScreenCover(isPresented: $showPaywall, onDismiss: { onFinish() }) {
                PaywallView {
                    showPaywall = false
                    onFinish()
                }
            }
            .onChange(of: state.stepIndex) { old, new in
                slideDirection = new > old ? 1 : -1
            }
            .onReceive(NotificationCenter.default.publisher(for: .onboardingContinueAfterResult)) { _ in
                state.advance()
            }
    }

    @ViewBuilder
    private var content: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            stepView
                .id(state.stepIndex)
                .transition(slideTransition)
        }
    }

    private var slideTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: slideDirection > 0 ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: slideDirection > 0 ? .leading : .trailing).combined(with: .opacity)
        )
    }

    @ViewBuilder
    private var stepView: some View {
        switch state.stepIndex {
        case 0: HookScreen()
        case 1: RoleScreen()
        case 2: PositionScreen()
        case 3: LevelScreen()
        case 4: GoalScreen()
        case 5: StrugglesScreen()
        case 6: ReviewHabitScreen()
        case 7: SocialProofScreen()
        case 8: PlanSummaryScreen()
        case 9: AccountScreen()
        case 10: AhaMomentScreen()
        default: NotificationsScreen()
        }
    }
}

// MARK: - Shared step chrome

/// Navigation + progress chrome for every screen after the hook.
struct StepChrome<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: Content

    @Environment(OnboardingState.self) private var state

    /// The progress bar runs from screen 2 through the account step.
    private var progress: Double {
        min(Double(state.stepIndex) / 9.0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button {
                    Haptics.light()
                    state.back()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.card, in: .circle)
                }
                .accessibilityLabel("Back")
                ProgressView(value: progress)
                    .tint(Theme.accent)
                    .progressViewStyle(.linear)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            content
                .padding(.top, 16)
        }
        .onAppear { Analytics.shared.screen(title) }
    }
}

// MARK: - Helpers

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func celebrate() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
