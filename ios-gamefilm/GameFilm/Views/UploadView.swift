import PhotosUI
import SwiftUI

struct UploadView: View {
    @Environment(PlayStore.self) private var store
    @State private var model = UploadViewModel()
    @State private var pickerItem: PhotosPickerItem?
    @State private var position: PlayerPosition = .wr
    @State private var isImporting = false
    @State private var showAll = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    PillSegmented(options: PlayerPosition.allCases, selection: $position, title: { $0.rawValue })
                        .disabled(model.isProcessing)
                    if model.isProcessing || model.completedPlay != nil {
                        processingCard
                            .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        pipelineHint
                    }
                    recentClips
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.isProcessing)
            }
            .scrollIndicators(.hidden)
            .background(Theme.canvas)
            .navigationTitle("Upload")
            .navigationDestination(isPresented: $showAll) { AllClipsView() }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await importItem(item) }
        }
        .alert("Couldn't process clip", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.errorMessage ?? "") }
        .sensoryFeedback(.success, trigger: model.completedPlay?.id)
    }

    private func importItem(_ item: PhotosPickerItem) async {
        isImporting = true
        defer {
            isImporting = false
            pickerItem = nil
        }
        do {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                model.errorMessage = "That clip couldn't be loaded."
                return
            }
            model.start(movie: movie, position: position, store: store)
        } catch {
            model.errorMessage = "That clip couldn't be loaded from your library."
        }
    }

    // MARK: Hero

    private var heroCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Theme.accent, in: .circle)
                .shadow(color: Theme.accent.opacity(0.35), radius: 12, y: 6)
                .symbolEffect(.bounce, value: isImporting)
            VStack(spacing: 4) {
                Text("Upload your film")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text("Any phone clip. We do the rest.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            PhotosPicker(selection: $pickerItem, matching: .videos, photoLibrary: .shared()) {
                HStack(spacing: 8) {
                    if isImporting { ProgressView().tint(.white) }
                    Text(isImporting ? "Importing…" : "Choose clip")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Theme.accent, in: .capsule)
            }
            .buttonStyle(PressableStyle())
            .disabled(model.isProcessing || isImporting)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 22)
    }

    private var pipelineHint: some View {
        HStack(spacing: 0) {
            hintItem(symbol: "person.fill.viewfinder", text: "Isolate player")
            hintItem(symbol: "ruler", text: "Calibrate field")
            hintItem(symbol: "speedometer", text: "Render stats")
        }
        .card(padding: 14)
    }

    private func hintItem(symbol: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Theme.accentSoft, in: .circle)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Processing

    private var processingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(model.completedPlay == nil ? "Processing \(model.clipName)" : "Telemetry ready")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                if model.isProcessing {
                    Button("Cancel") { model.cancel() }
                        .font(.subheadline.weight(.medium))
                        .tint(Theme.secondary)
                }
            }
            .padding(.bottom, 14)

            StepRow(title: "Player isolation", state: model.isolation, isLast: false)
            StepRow(title: "Field calibration", state: model.calibration, isLast: false,
                    detail: String(format: "%.0f yds across", store.calibration.yardsAcross))
            StepRow(title: "Rendering telemetry", state: model.rendering, isLast: model.completedPlay == nil)

            aiSection

            if let play = model.completedPlay {
                Button {
                    store.open(play)
                    model.reset()
                } label: {
                    Text("View analysis · score \(play.metrics.score)")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 14)
            }
        }
        .card()
    }

    // MARK: AI breakdown

    @ViewBuilder
    private var aiSection: some View {
        if AuthManager.shared.user != nil, model.completedPlay != nil {
            switch model.aiStep {
            case .idle:
                EmptyView()
            case .active(let step):
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI breakdown").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        Text(step).font(.caption).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                }
                .padding(.top, 12)
            case .done:
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Theme.accent, in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI breakdown ready").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        Text("Coach-grade notes on this play").font(.caption).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                }
                .padding(.top, 12)
            case .failed(let message):
                VStack(alignment: .leading, spacing: 8) {
                    Text("AI breakdown couldn't finish").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                    Text(message).font(.caption).foregroundStyle(Theme.secondary)
                    Button("Try again") {
                        Haptics.light()
                        if let play = model.completedPlay { model.startAI(play: play, store: store) }
                    }
                    .font(.caption.weight(.bold))
                    .tint(Theme.accent)
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: Recent

    private var recentClips: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Recent clips").font(.title3.weight(.bold)).foregroundStyle(Theme.ink)
                Spacer()
                if store.plays.count > 4 {
                    Button { showAll = true } label: {
                        HStack(spacing: 4) {
                            Text("See all")
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                    }
                }
            }
            .padding(.bottom, 6)

            if store.plays.isEmpty {
                Text("Your analyzed clips will show up here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 10)
            }

            let recent = Array(store.sortedPlays.prefix(4))
            ForEach(recent) { play in
                ClipRow(play: play)
                if play.id != recent.last?.id {
                    Divider().overlay(Theme.hairline).padding(.leading, 64)
                }
            }

            if store.hasSamples {
                Button("Clear sample plays") {
                    withAnimation { store.clearSamples() }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            }
        }
        .card()
    }
}

struct ClipRow: View {
    @Environment(PlayStore.self) private var store
    let play: Play

    var body: some View {
        Button { store.open(play) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 50, height: 50)
                    .background(Theme.chip, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(play.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                        ClipStateBadge(play: play)
                    }
                }
                Spacer()
                ScoreRing(score: play.metrics.score, size: 46, lineWidth: 4, color: Theme.success)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary.opacity(0.6))
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { store.delete(play) }
            }
        }
    }

    private var icon: String {
        switch play.source {
        case .recorded: "record.circle"
        case .uploaded: "play.fill"
        case .sample: "sparkles"
        }
    }

    private var subtitle: String {
        let date = play.date.formatted(.relative(presentation: .named))
        return play.source == .sample ? "Sample · \(play.position.rawValue)" : "\(play.position.rawValue) · \(date)"
    }
}

private struct StepRow: View {
    let title: String
    let state: StepState
    let isLast: Bool
    var detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                indicator
                if !isLast {
                    Rectangle()
                        .fill(state == .done ? Theme.success.opacity(0.4) : Theme.hairline)
                        .frame(width: 3, height: 28)
                        .clipShape(.capsule)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(isActive ? .semibold : .regular))
                    .foregroundStyle(state == .waiting ? Theme.secondary : Theme.ink)
                Text(statusText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .contentTransition(.numericText())
            }
            .padding(.top, 6)
            Spacer()
        }
        .animation(.spring(response: 0.35), value: state)
    }

    private var isActive: Bool {
        if case .active = state { return true }
        return false
    }

    private var statusText: String {
        switch state {
        case .waiting: return "Waiting"
        case .done: return detail.map { "Done · \($0)" } ?? "Done"
        case let .active(progress):
            if let progress { return "\(Int(progress * 100))%" }
            return "Working…"
        }
    }

    @ViewBuilder
    private var indicator: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Theme.success, in: .circle)
                .transition(.scale)
        case let .active(progress):
            ZStack {
                Circle().stroke(Theme.accentSoft, lineWidth: 5)
                if let progress {
                    Circle()
                        .trim(from: 0, to: max(progress, 0.03))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else {
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .phaseAnimator([0.0, 360.0]) { view, angle in
                            view.rotationEffect(.degrees(angle))
                        } animation: { _ in .linear(duration: 0.9) }
                }
            }
            .frame(width: 30, height: 30)
            .padding(2)
        case .waiting:
            Circle()
                .stroke(Theme.hairline, lineWidth: 3)
                .frame(width: 30, height: 30)
                .padding(2)
        }
    }
}

struct AllClipsView: View {
    @Environment(PlayStore.self) private var store

    var body: some View {
        List {
            ForEach(store.sortedPlays) { play in
                ClipRow(play: play)
                    .listRowBackground(Theme.card)
            }
            .onDelete { offsets in
                let plays = store.sortedPlays
                for index in offsets { store.delete(plays[index]) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle("All clips")
    }
}
