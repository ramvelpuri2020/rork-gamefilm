import PostgREST
import Supabase
import SwiftUI
import PhotosUI
import StoreKit
import UserNotifications

// MARK: - Screen 9: Your plan

struct PlanSummaryScreen: View {
    @Environment(OnboardingState.self) private var state
    @State private var celebrate = false

    private var headline: String {
        let who = state.role == .player ? "as a \(state.level?.rawValue ?? "") \(state.position?.rawValue ?? "player")"
              : "as a \(state.role?.rawValue ?? "") focused on \(state.position?.rawValue ?? "")"
        return "Based on your goal to \(state.goal?.rawValue.lowercased() ?? "get better") \(who), here's what GameFilm will work on."
    }

    private var focusAreas: [(String, String, String)] {
        var areas: [(String, String, String)] = []
        for struggle in state.struggles {
            areas.append((struggle.rawValue, drill(for: struggle), symbol(for: struggle)))
        }
        if areas.isEmpty { areas.append(("Fundamentals", "Clean, consistent reps with measurable breakdowns.", "chart.line.uptrend.xyaxis")) }
        areas.append(("Film habits", "One breakdown per rep so progress is visible, not a feeling.", "film.stack.fill"))
        return areas
    }

    private func drill(for struggle: OnboardingStruggle) -> String {
        switch struggle {
        case .defenses: "Tag coverage looks and pre-snap reads on every clip."
        case .routes: "Route depth, separation and break timing on every route."
        case .tackling: "Angles, approach speed and contact timing, rep by rep."
        case .footwork: "First-step quickness and foot placement measured per rep."
        case .decisions: "Decision points flagged with what the film showed."
        case .unknown: "We find the pattern for you — start with your next clip."
        }
    }

    private func symbol(for struggle: OnboardingStruggle) -> String {
        switch struggle {
        case .defenses: "eye.fill"
        case .routes: "arrow.trianglehead.turn.up.right.diamond.fill"
        case .tackling: "shield.lefthalf.filled"
        case .footwork: "shoeprint.fill"
        case .decisions: "brain.head.profile"
        case .unknown: "questionmark.circle.fill"
        }
    }

    private var reviews: [(String, String)] {
        [("Finally shows me what my coach means by “run the route harder.” My route depth went from 9 to 14 yards in three weeks.", "Darius · Varsity WR"),
         ("I break down our whole line in ten minutes after practice now. This used to take my whole Sunday.", "Coach M. · Texas"),
         ("My son's reads got so much cleaner once we could actually see the coverage pre-snap.", "Kelsey · Football mom")]
    }

    var body: some View {
        StepChrome(title: "Your plan is ready 🏈", subtitle: "Built from your answers — change it any time.") {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Celebration burst
                        HStack(spacing: 14) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 26, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 52, height: 52)
                                .background(Theme.success, in: .circle)
                                .scaleEffect(celebrate ? 1 : 0.3)
                                .animation(.spring(response: 0.4, dampingFraction: 0.55), value: celebrate)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Plan locked in")
                                    .font(.headline)
                                    .foregroundStyle(Theme.ink)
                                Text("Personalized from your 6 answers")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .card()
                        .padding(.horizontal, 24)
                        .onAppear { celebrate = true }

                        Text(headline)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.secondary)
                            .padding(.horizontal, 24)

                        ForEach(focusAreas, id: \.0) { area in
                            HStack(spacing: 12) {
                                Image(systemName: area.2)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 38, height: 38)
                                    .background(Theme.accentSoft, in: .circle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(area.0).font(.headline).foregroundStyle(Theme.ink)
                                    Text(area.1).font(.caption).foregroundStyle(Theme.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Theme.card, in: .rect(cornerRadius: 20))
                            .padding(.horizontal, 24)
                        }

                        // Social proof — App Store–style reviews
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                StarsRow()
                                Text("4.9 on the App Store")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(Theme.ink)
                            }
                            ForEach(reviews, id: \.1) { review in
                                VStack(alignment: .leading, spacing: 5) {
                                    StarsRow()
                                    Text(review.0)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(review.1)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(Theme.chip, in: .rect(cornerRadius: 16))
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 4)

                        // Streak hook
                        HStack(spacing: 12) {
                            Image(systemName: "flame.fill")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Day 1 streak starts now")
                                    .font(.subheadline.weight(.heavy))
                                    .foregroundStyle(Theme.ink)
                                Text("Break down one clip today to keep it going.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .padding(.horizontal, 24)
                        .padding(.top, 2)
                    }
                    .padding(.bottom, 16)
                }
                StepFooterButton(label: { Text("Save my plan").frame(maxWidth: .infinity) }, enabled: true) {
                    Haptics.celebrate()
                    state.advance()
                }
            }
        }
        .onAppear { Haptics.celebrate() }
    }
}

// MARK: - Screen 10: Account

struct AccountScreen: View {
    @Environment(OnboardingState.self) private var state
    @Environment(AuthManager.self) private var auth
    @State private var isWorking = false

    var body: some View {
        StepChrome(title: "Save your analysis", subtitle: "Your plan, clips and progress travel with you.") {
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                Button {
                    Task { await signIn("apple") }
                } label: {
                    HStack(spacing: 10) {
                        if isWorking { ProgressView().tint(.white) }
                        Image(systemName: "apple.logo")
                        Text("Continue with Apple")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.ink))
                .padding(.horizontal, 24)

                Button {
                    Task { await signIn("google") }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "g.circle")
                        Text("Continue with Google")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .disabled(isWorking)

                Spacer(minLength: 0)
            }
        }
        .onChange(of: auth.user) { _, user in
            if let user {
                isWorking = false
                Task { await finishSignIn(user) }
            }
        }
    }

    private func signIn(_ provider: String) async {
        isWorking = true
        await auth.signIn(provider: provider)
        if auth.user == nil { isWorking = false }
    }

    /// Persists the onboarding answers to the profile and links the store customer.
    private func finishSignIn(_ user: AuthManager.User) async {
        await PurchaseManager.shared.handleSignIn(userID: user.id)
        let row = OnboardingUpsert(
            id: user.id,
            email: user.email,
            name: user.displayName,
            onboarding: OnboardingAnswers(from: state),
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        try? await supabase.from("profiles").upsert(row).execute()
        Analytics.shared.track(event: "account", screen: "Account", answer: "signed_in")
        state.advance()
    }
}

nonisolated struct OnboardingUpsert: Codable {
    var id: String
    var email: String
    var name: String
    var onboarding: OnboardingAnswers
    var updated_at: String
}

nonisolated struct OnboardingAnswers: Codable {
    var role: String?
    var position: String?
    var level: String?
    var goal: String?
    var struggles: [String]
    var reviewHabit: String?
    var savedAt: Date

    @MainActor init(from state: OnboardingState) {
        role = state.role?.rawValue
        position = state.position?.rawValue
        level = state.level?.rawValue
        goal = state.goal?.rawValue
        struggles = state.struggles.map(\.rawValue)
        reviewHabit = state.reviewHabit?.rawValue
        savedAt = Date()
    }
}

// MARK: - Screen 11: Aha moment — one free real analysis

struct AhaMomentScreen: View {
    @Environment(OnboardingState.self) private var state
    @Environment(PlayStore.self) private var store
    @Environment(CloudSync.self) private var sync
    @Environment(\.requestPaywall) private var requestPaywall

    @State private var pickerItem: PhotosPickerItem?
    @State private var isCheckingQuota = true
    @State private var quotaUsed = false
    @State private var isProcessing = false
    @State private var stage = "Getting your clip ready"
    @State private var resultPlay: Play?
    @State private var errorText: String?
    @State private var cleanupTask: Task<Void, Never>?

    private let stageLabels = ["Detecting players", "Reading the formation", "Finding key plays"]

    var body: some View {
        StepChrome(title: "Try it on a clip", subtitle: "One free breakdown on us. See what your film has been hiding.") {
            ZStack {
                if let play = resultPlay {
                    AhaResultView(play: play)
                } else if isProcessing {
                    AhaProgressView(stages: stageLabels, stage: stage)
                } else {
                    AhaPickerView(
                        pickerItem: $pickerItem,
                        isCheckingQuota: isCheckingQuota,
                        quotaUsed: quotaUsed,
                        errorText: errorText,
                        onSample: runSampleAnalysis
                    )
                }
            }
        }
        .task { await checkQuota() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task { await runAnalysis(pickerItem: item) }
        }
        .onDisappear { cleanupTask?.cancel() }
    }

    // MARK: Quota — one free analysis per account

    private func checkQuota() async {
        guard let user = AuthManager.shared.user else { return }
        do {
            let rows: [QuotaRow] = try await supabase
                .from("profiles")
                .select("free_analysis_used")
                .eq("id", value: user.id)
                .execute()
                .value
            quotaUsed = rows.first?.free_analysis_used ?? false
        } catch {
            quotaUsed = false
        }
        isCheckingQuota = false
    }

    nonisolated private struct QuotaRow: Codable {
        let free_analysis_used: Bool?
    }

    private func markQuotaUsed() async {
        guard let user = AuthManager.shared.user else { return }
        try? await supabase.from("profiles")
            .update(["free_analysis_used": true])
            .eq("id", value: user.id)
            .execute()
    }

    // MARK: Analysis

    private func runSampleAnalysis() {
        guard let sample = Bundle.main.url(forResource: "SampleClip", withExtension: "mp4") else {
            errorText = "The sample clip is missing from the app bundle."
            return
        }
        Task { await analyze(sourceURL: sample, isSample: true, pickedName: nil) }
    }

    private func runAnalysis(pickerItem: PhotosPickerItem) async {
        guard let movie = try? await pickerItem.loadTransferable(type: PickedMovie.self) else {
            errorText = "That clip couldn't be opened. Try another one."
            return
        }
        await analyze(sourceURL: movie.url, isSample: false, pickedName: movie.url.lastPathComponent)
    }

    private func analyze(sourceURL: URL, isSample: Bool, pickedName: String?) async {
        isProcessing = true
        errorText = nil
        stage = stageLabels[0]
        defer { isProcessing = false }

        do {
            // 1. Compress to 720p before anything leaves the device.
            let compressed = try await VideoCompressor.compress(url: sourceURL)

            // 2. Real on-device analysis with staged progress.
            let clip = try await ClipProcessor.process(url: compressed) { [self] fraction in
                Task { @MainActor in
                    stage = stageLabels[min(Int(fraction * Double(stageLabels.count)), stageLabels.count - 1)]
                }
            }
            stage = stageLabels[2]
            let cal = store.calibration
            let geometry = TelemetryEngine.Geometry(
                yardsAcross: cal.yardsAcross,
                aspect: clip.displaySize.height / max(clip.displaySize.width, 1),
                downfieldSign: cal.downfieldSign
            )
            let position = mappedPosition
            let (metrics, insights) = TelemetryEngine.analyze(samples: clip.samples, geometry: geometry, position: position)

            // 3. Register the compressed file as the play's video so it syncs like any clip.
            let storedName = "onboarding-\(UUID().uuidString).mp4"
            let storedURL = PlayStore.clipsURL.appendingPathComponent(storedName)
            if !isSample {
                try? FileManager.default.removeItem(at: sourceURL)
            }
            try FileManager.default.copyItem(at: compressed, to: storedURL)
            try? FileManager.default.removeItem(at: compressed)

            let play = Play(
                title: "Your first breakdown",
                position: position,
                date: .now,
                source: .uploaded,
                videoFileName: storedName,
                duration: clip.duration,
                frameWidth: clip.displaySize.width,
                frameHeight: clip.displaySize.height,
                yardsAcross: cal.yardsAcross,
                downfieldSign: cal.downfieldSign,
                samples: clip.samples,
                metrics: metrics,
                insights: insights
            )
            store.add(play)
            resultPlay = play
            await markQuotaUsed()
            Analytics.shared.track(event: "analysis", screen: "AhaMoment", answer: isSample ? "sample" : "picked")

            // 4. Delete the stored video only after the result is saved AND uploaded.
            cleanupTask = Task { await deleteAfterUpload(play: play) }
            sync.scheduleSync()
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? "The analysis didn't finish. Try another clip."
        }
    }

    /// Never deletes before the result is saved; deletes the local copy once the cloud copy exists.
    private func deleteAfterUpload(play: Play) async {
        for _ in 0..<120 {
            if Task.isCancelled { return }
            if store.plays.first(where: { $0.id == play.id })?.videoUploaded == true {
                if let name = play.videoFileName {
                    try? FileManager.default.removeItem(at: PlayStore.clipsURL.appendingPathComponent(name))
                }
                return
            }
            sync.scheduleSync()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private var mappedPosition: PlayerPosition {
        switch state.position {
        case .qb: .qb
        case .wr, .te: .wr
        case .rb: .rb
        default: .db
        }
    }
}

// MARK: Aha subviews

private struct AhaPickerView: View {
    @Binding var pickerItem: PhotosPickerItem?
    let isCheckingQuota: Bool
    let quotaUsed: Bool
    let errorText: String?
    let onSample: () -> Void

    @Environment(\.requestPaywall) private var requestPaywall

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)
            if isCheckingQuota {
                ProgressView().tint(Theme.accent)
            } else if quotaUsed {
                Image(systemName: "lock.fill")
                    .font(.title)
                    .foregroundStyle(Theme.accent)
                Text("You've used your free breakdown")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Button("Unlock unlimited with Pro") {
                    Haptics.light()
                    requestPaywall()
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
                .padding(.horizontal, 24)
            } else {
                PhotosPicker(selection: $pickerItem, matching: .videos) {
                    HStack(spacing: 10) {
                        Image(systemName: "video.badge.plus")
                        Text("Choose a clip from your library")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
                .padding(.horizontal, 24)

                Button {
                    Haptics.light()
                    onSample()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "wand.and.stars")
                        Text("Use the sample clip")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.horizontal, 24)
            }
            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(Theme.miss)
                    .padding(.horizontal, 24)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct AhaProgressView: View {
    let stages: [String]
    let stage: String

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 8)
            ZStack {
                Circle().stroke(Theme.accent.opacity(0.15), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(360))
                    .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: stage)
            }
            .frame(width: 72, height: 72)
            ForEach(Array(stages.enumerated()), id: \.offset) { index, label in
                HStack(spacing: 10) {
                    Image(systemName: label == stage ? "circle.dotted" : "checkmark.circle.fill")
                        .foregroundStyle(label == stage ? Theme.accent : Theme.success)
                    Text(label)
                        .font(.subheadline.weight(label == stage ? .bold : .regular))
                        .foregroundStyle(label == stage ? Theme.ink : Theme.secondary)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Partial result: the numbers are free, the detailed fixes are the money shot — locked.
private struct AhaResultView: View {
    let play: Play

    @Environment(\.requestPaywall) private var requestPaywall

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    MetricTile(value: String(format: "%.1f mph", play.metrics.topSpeedMph), label: "Top speed")
                    MetricTile(value: String(format: "%.1f yd", play.metrics.routeDepthYds), label: "Route depth")
                    MetricTile(value: String(format: "%.0f", play.metrics.score), label: "Play score")
                }
                .padding(.horizontal, 24)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Detailed fixes").font(.headline).foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: "lock.fill").foregroundStyle(Theme.accent)
                    }
                    ForEach(play.insights.prefix(3)) { insight in
                        Text(insight.text)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                            .blur(radius: 5)
                            .allowsHitTesting(false)
                    }
                    Button {
                        Haptics.light()
                        requestPaywall()
                    } label: {
                        Text("Unlock detailed fixes with Pro")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
                }
                .padding(16)
                .background(Theme.card, in: .rect(cornerRadius: 20))
                .padding(.horizontal, 24)

                Button {
                    Haptics.light()
                    NotificationCenter.default.post(name: .onboardingContinueAfterResult, object: nil)
                } label: {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.horizontal, 24)
            }
            .padding(.vertical, 16)
        }
    }
}

extension Notification.Name {
    static let onboardingContinueAfterResult = Notification.Name("onboardingContinueAfterResult")
}

// MARK: - Screen 12: Notifications → Paywall

struct NotificationsScreen: View {
    @Environment(OnboardingState.self) private var state
    @Environment(\.requestPaywall) private var requestPaywall
    @State private var isWorking = false

    var body: some View {
        StepChrome(title: "Stay on your streak", subtitle: "Get notified when your analysis is ready.") {
            VStack(spacing: 0) {
                Spacer(minLength: 8)
                Image(systemName: "bell.badge")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.accent)
                    .padding(.bottom, 20)
                Button {
                    Task { await requestNotifications() }
                } label: {
                    HStack(spacing: 10) {
                        if isWorking { ProgressView().tint(.white) }
                        Text("Allow notifications")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
                .disabled(isWorking)
                .padding(.horizontal, 24)

                Button {
                    Haptics.light()
                    requestPaywall()
                } label: {
                    Text("Not now")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.top, 12)
                Spacer(minLength: 0)
            }
        }
    }

    private func requestNotifications() async {
        isWorking = true
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        isWorking = false
        requestPaywall()
    }
}

// MARK: - Paywall presentation

private struct RequestPaywallKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var requestPaywall: () -> Void {
        get { self[RequestPaywallKey.self] }
        set { self[RequestPaywallKey.self] = newValue }
    }
}
