import AVFoundation
import SwiftUI
import UIKit

struct AnalysisView: View {
    @Environment(PlayStore.self) private var store
    @Environment(CloudSync.self) private var sync
    @State private var purchases = PurchaseManager.shared
    @State private var showPaywall = false
    @State private var replay = ReplayController()
    @State private var downloadTask: Task<Void, Never>?
    @State private var isFullscreen = false
    @State private var isExporting = false
    @State private var exportedURL: URL?
    @State private var exportError: String?
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            Group {
                if let play = store.selectedPlay {
                    content(for: play)
                } else {
                    ScrollView {
                        EmptyCard(symbol: "chart.bar.xaxis", title: "No plays yet", message: "Record a rep in Telemetry or upload film to see your full breakdown here.")
                            .padding(16)
                    }
                }
            }
            .background(Theme.canvas)
            .navigationTitle("Analysis")
            .toolbar { toolbarContent }
        }
        .onAppear { loadSelected() }
        .sheet(isPresented: $showPaywall) {
            PaywallView { showPaywall = false }
        }
        .onChange(of: store.selectedPlay?.id) { _, _ in loadSelected() }
        .onDisappear { replay.pause() }
        .sheet(item: Binding(get: { exportedURL.map(ShareItem.init) }, set: { exportedURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
        .alert("Export failed", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(exportError ?? "") }
        .alert("Rename play", isPresented: $showRename) {
            TextField("Title", text: $renameText)
            Button("Save") {
                if let play = store.selectedPlay, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                    store.rename(play, to: renameText)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this play?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let play = store.selectedPlay { withAnimation { store.delete(play) } }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Section("Switch play") {
                    ForEach(store.sortedPlays) { play in
                        Button {
                            store.selectedPlayID = play.id
                        } label: {
                            if play.id == store.selectedPlay?.id {
                                Label(play.title, systemImage: "checkmark")
                            } else {
                                Text(play.title)
                            }
                        }
                    }
                }
                if store.selectedPlay != nil {
                    Section {
                        Button("Rename", systemImage: "pencil") {
                            renameText = store.selectedPlay?.title ?? ""
                            showRename = true
                        }
                        Button("Delete play", systemImage: "trash", role: .destructive) { showDeleteConfirm = true }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("Play options")
        }
    }

    private func loadSelected() {
        downloadTask?.cancel()
        guard let play = store.selectedPlay else {
            replay.tearDown()
            return
        }
        let localURL = store.videoURL(for: play)
        replay.load(play: play, videoURL: localURL)
        guard localURL == nil, play.videoUploaded else { return }
        downloadTask = Task {
            guard let url = await sync.ensureLocalVideo(for: play), !Task.isCancelled,
                  store.selectedPlay?.id == play.id else { return }
            replay.load(play: play, videoURL: url)
        }
    }

    // MARK: Content

    private func content(for play: Play) -> some View {
        let geometry = TelemetryEngine.Geometry(yardsAcross: play.yardsAcross, aspect: play.aspect, downfieldSign: play.downfieldSign)
        let hasVideo = store.videoURL(for: play) != nil
        return ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(play.title)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Spacer()
                        ClipStateBadge(play: play)
                        Text(play.source == .sample ? "Sample" : play.position.rawValue)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Theme.accentSoft, in: .capsule)
                    }
                    ReplayStage(play: play, replay: replay, geometry: geometry)
                        .frame(height: 230)
                        .clipShape(.rect(cornerRadius: 18))
                    ReplayControls(play: play, replay: replay) { isFullscreen = true }
                }
                .card(padding: 14)

                HStack(spacing: 10) {
                    MetricTile(value: String(format: "%.1f mph", play.metrics.topSpeedMph), label: "Top speed")
                    MetricTile(value: String(format: "%.1f yd", play.metrics.routeDepthYds), label: "Route depth")
                    MetricTile(value: play.metrics.breakDuration.map { String(format: "%.2f s", $0) } ?? "–", label: "Break efficiency")
                }

                HStack(spacing: 18) {
                    ScoreRing(score: play.metrics.score, size: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Play score").font(.subheadline).foregroundStyle(Theme.secondary)
                        Text(play.metrics.headline)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(String(format: "%.1f yds covered · %.1fs", play.metrics.distanceYds, play.duration))
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
                .card()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("AI insights").font(.subheadline.weight(.medium)).foregroundStyle(Theme.secondary)
                        if !purchases.isPro {
                            Spacer()
                            Button {
                                Haptics.light()
                                showPaywall = true
                            } label: {
                                Label("Pro", systemImage: "lock.fill")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Theme.accent, in: .capsule)
                            }
                        }
                    }
                    ForEach(play.insights) { insight in
                        Button {
                            replay.pause()
                            withAnimation(.easeInOut) { replay.seek(to: insight.time) }
                        } label: {
                            InsightRow(insight: insight)
                        }
                        .buttonStyle(.plain)
                        .disabled(!purchases.isPro)
                        .opacity(purchases.isPro ? 1 : 0.75)
                        if insight.id != play.insights.last?.id {
                            Divider().overlay(Theme.hairline).padding(.leading, 48)
                        }
                    }
                    if !purchases.isPro {
                        Button {
                            Haptics.light()
                            showPaywall = true
                        } label: {
                            Text("Unlock detailed fixes with Pro").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
                    }
                }
                .card()

                if let ai = play.aiInsights {
                    AIBreakdownCard(
                        ai: ai,
                        isPro: purchases.isPro,
                        onLocked: {
                            Haptics.light()
                            showPaywall = true
                        },
                        seek: { seconds in
                            replay.pause()
                            withAnimation(.easeInOut) { replay.seek(to: seconds) }
                        }
                    )
                }

                Button {
                    Task { await export(play) }
                } label: {
                    HStack(spacing: 10) {
                        if isExporting { ProgressView().tint(.white) }
                        Text(isExporting ? "Rendering clip…" : (hasVideo ? "Export broadcast clip" : "Record or upload film to export"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle(tint: hasVideo ? Theme.accent : Theme.secondary.opacity(0.5)))
                .disabled(!hasVideo || isExporting)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .fullScreenCover(isPresented: $isFullscreen) {
            FullscreenReplay(play: play, replay: replay, geometry: geometry)
        }
    }

    private func export(_ play: Play) async {
        guard let url = store.videoURL(for: play) else { return }
        replay.pause()
        isExporting = true
        defer { isExporting = false }
        do {
            exportedURL = try await BroadcastExporter.export(play: play, videoURL: url)
        } catch {
            exportError = (error as? LocalizedError)?.errorDescription ?? "The broadcast clip couldn't be rendered."
        }
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: Stage

struct ReplayStage: View {
    let play: Play
    let replay: ReplayController
    let geometry: TelemetryEngine.Geometry
    var showsLabels: Bool = true

    var body: some View {
        let t = replay.currentTime
        let visible = play.samples.filter { $0.t <= t }
        let current = TelemetryEngine.sampleAt(time: t, in: play.samples)
        let speeds = TelemetryEngine.speeds(play.samples, geometry: geometry)
        let speed = TelemetryEngine.speedAt(time: t, samples: play.samples, speeds: speeds)
        let depth = current.map { max(0, geometry.downfield(from: play.samples.first ?? $0, to: $0)) } ?? 0
        let showBreak = (play.metrics.breakTime ?? .infinity) <= t
        let contentSize = CGSize(width: play.frameWidth, height: play.frameHeight)

        ZStack {
            if let player = replay.player {
                Color.black
                PlayerLayerView(player: player)
            } else {
                FieldBackdrop()
            }
            TelemetryOverlay(
                trail: visible,
                current: current,
                speedMph: speed,
                depthYds: depth,
                breakPoint: showBreak ? play.metrics.breakX.flatMap { x in play.metrics.breakY.map { CGPoint(x: x, y: $0) } } : nil,
                breakDuration: play.metrics.breakDuration,
                playerHeight: replay.player == nil ? 0.08 : 0.16,
                contentSize: contentSize,
                fill: replay.player == nil
            )
        }
    }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer {
            // swiftlint:disable:next force_cast
            layer as! AVPlayerLayer
        }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: LayerView, context: Context) {
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
    }
}

struct ReplayControls: View {
    let play: Play
    let replay: ReplayController
    var onFullscreen: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Button { replay.togglePlay() } label: {
                Image(systemName: replay.isPlaying ? "pause.fill" : "play.fill")
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.ink, in: .circle)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(replay.isPlaying ? "Pause" : "Play")

            VStack(alignment: .leading, spacing: 6) {
                Scrubber(
                    progress: replay.currentTime / max(replay.duration, 0.01),
                    marker: play.metrics.breakTime.map { $0 / max(replay.duration, 0.01) }
                ) { fraction in
                    replay.pause()
                    replay.seek(to: fraction * replay.duration)
                }
                Text("\(replay.currentTime.timecode) / \(replay.duration.timecode)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }

            if let onFullscreen {
                Button(action: onFullscreen) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Theme.chip, in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Fullscreen")
            }
        }
    }
}

struct Scrubber: View {
    let progress: Double
    var marker: Double?
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let p = CGFloat(min(max(progress, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.chip).frame(height: 6)
                Capsule().fill(Theme.accent).frame(width: max(width * p, 6), height: 6)
                if let marker {
                    Rectangle()
                        .fill(Theme.ink)
                        .frame(width: 3, height: 14)
                        .offset(x: width * CGFloat(min(max(marker, 0), 1)) - 1.5)
                }
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.15), radius: 3)
                    .offset(x: width * p - 10)
            }
            .frame(height: 22)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in onSeek(Double(min(max(value.location.x / max(width, 1), 0), 1))) }
            )
        }
        .frame(height: 22)
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(Int(progress * 100)) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSeek(min(progress + 0.05, 1))
            case .decrement: onSeek(max(progress - 0.05, 0))
            @unknown default: break
            }
        }
    }
}

struct InsightRow: View {
    let insight: Insight

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: insight.kind.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Theme.accentSoft, in: .rect(cornerRadius: 10))
            Text(insight.text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Text(insight.time.timecode)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondary.opacity(0.6))
        }
        .padding(.vertical, 8)
        .contentShape(.rect)
    }
}

struct FullscreenReplay: View {
    let play: Play
    let replay: ReplayController
    let geometry: TelemetryEngine.Geometry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ReplayStage(play: play, replay: replay, geometry: geometry)
                .ignoresSafeArea()
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.94), in: .circle)
                    }
                    .accessibilityLabel("Close")
                }
                Spacer()
                ReplayControls(play: play, replay: replay)
                    .padding(14)
                    .background(.white, in: .rect(cornerRadius: 24))
            }
            .padding(16)
        }
    }
}

/// The AI-generated coach breakdown. Pro sees everything; free sees the summary
/// plus the first couple of points with the rest teased behind the paywall.
struct AIBreakdownCard: View {
    let ai: AIInsightResult
    let isPro: Bool
    let onLocked: () -> Void
    let seek: (Double) -> Void

    private var freeLimit: Int { 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
                Text("AI coach breakdown").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                Spacer()
                ScoreRing(score: ai.score, size: 44)
            }

            Text(ai.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !ai.strengths.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(ai.strengths.indices, id: \.self) { index in
                        if isPro || index < freeLimit {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.success)
                                    .padding(.top, 2)
                                Text(ai.strengths[index])
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Theme.ink)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                }
            }

            ForEach(ai.issues.indices, id: \.self) { index in
                issueRow(index: index, issue: ai.issues[index])
                if index < ai.issues.count - 1 {
                    Divider().overlay(Theme.hairline)
                }
            }

            if isPro, !ai.drills.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Drills").font(.caption.weight(.heavy)).foregroundStyle(Theme.secondary)
                    ForEach(ai.drills.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ai.drills[index].name).font(.caption.weight(.bold)).foregroundStyle(Theme.ink)
                            Text(ai.drills[index].why).font(.caption).foregroundStyle(Theme.secondary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .padding(10)
                .background(Theme.chip, in: .rect(cornerRadius: 14))
            }

            if !isPro {
                Button {
                    Haptics.light()
                    onLocked()
                } label: {
                    Label("Unlock the full breakdown with Pro", systemImage: "lock.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.accent, in: .capsule)
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private func issueRow(index: Int, issue: AIInsightIssue) -> some View {
        let locked = !isPro && index >= freeLimit
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: locked ? "lock.fill" : "exclamationmark.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(locked ? Theme.secondary : Theme.accent)
                .padding(.top, 2)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(issue.title).font(.caption.weight(.bold)).foregroundStyle(Theme.ink)
                if !locked {
                    Text(issue.detail).font(.caption).foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.leading)
                } else {
                    Text("Detailed fix available with Pro")
                        .font(.caption.italic()).foregroundStyle(Theme.secondary)
                }
            }
            Spacer(minLength: 4)
            if let seconds = issue.timestampSeconds, !locked {
                Button(seconds.timecode) {
                    Haptics.light()
                    seek(seconds)
                }
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .tint(Theme.accent)
            }
        }
    }
}
