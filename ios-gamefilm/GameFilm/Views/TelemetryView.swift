import SwiftUI
import UIKit

struct TelemetryView: View {
    @Environment(PlayStore.self) private var store
    @Environment(CameraModel.self) private var camera
    @State private var overlayMode: OverlayMode = .speed
    @State private var position: PlayerPosition = .wr
    @State private var showCalibration = false
    @State private var lockPulse: CGPoint?
    @State private var recordTrigger = 0
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            cameraLayer
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                if camera.status == .running && !camera.isPlayerLocked && !camera.isRecording {
                    Text("Tap a player to lock tracking")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.9), in: .capsule)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
                controlPanel
            }
        }
        .sheet(isPresented: $showCalibration) { CalibrationSheet() }
        .onChange(of: store.calibration) { _, newValue in camera.updateCalibration(newValue) }
        .alert("Recording failed", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Camera

    @ViewBuilder
    private var cameraLayer: some View {
        switch camera.status {
        case .running:
            GeometryReader { proxy in
                ZStack {
                    CameraPreview(session: camera.engine.session, rotation: camera.rotation)
                    TelemetryOverlay(
                        trail: overlayMode == .speed ? Array(camera.trail.suffix(30)) : camera.trail,
                        current: camera.trail.last,
                        speedMph: camera.liveSpeed,
                        depthYds: camera.liveDepth,
                        showsSpeed: overlayMode == .speed || camera.isRecording,
                        showsRoute: overlayMode != .speed || camera.isRecording,
                        showsBreak: false,
                        playerHeight: camera.playerBox?.height ?? 0.18,
                        contentSize: camera.frameSize,
                        fill: true
                    )
                    if let box = camera.playerBox {
                        let mapper = FrameMapper(contentSize: camera.frameSize, viewSize: proxy.size, fill: true)
                        let origin = mapper.point(box.minX, box.minY)
                        let end = mapper.point(box.maxX, box.maxY)
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                            .frame(width: end.x - origin.x, height: end.y - origin.y)
                            .position(x: (origin.x + end.x) / 2, y: (origin.y + end.y) / 2)
                            .allowsHitTesting(false)
                            .animation(.linear(duration: 0.08), value: box)
                    }
                    if let lockPulse {
                        Circle()
                            .stroke(Theme.accent, lineWidth: 3)
                            .frame(width: 70, height: 70)
                            .position(lockPulse)
                            .transition(.scale.combined(with: .opacity))
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { location in
                    let mapper = FrameMapper(contentSize: camera.frameSize, viewSize: proxy.size, fill: true)
                    camera.lock(at: mapper.normalized(location))
                    withAnimation(.spring(response: 0.3)) { lockPulse = location }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task {
                        try? await Task.sleep(for: .milliseconds(600))
                        withAnimation(.easeOut) { lockPulse = nil }
                    }
                }
            }
        case .unauthorized:
            CameraMessage(
                symbol: "video.slash.fill",
                title: "Camera access is off",
                message: "GameFilm needs the camera to track players and render live telemetry.",
                actionTitle: "Open Settings"
            ) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        case .noDevice:
            CameraMessage(symbol: "camera.fill", title: "No camera found", message: "Connect a camera or upload a clip from the Upload tab instead.", actionTitle: nil, action: nil)
        case let .failed(message):
            CameraMessage(symbol: "exclamationmark.triangle.fill", title: "Camera unavailable", message: message, actionTitle: nil, action: nil)
        case .idle:
            Color.black
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            GlassPill {
                if camera.isRecording, let start = camera.recordingStartedAt {
                    TimelineView(.periodic(from: start, by: 0.5)) { context in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.miss).frame(width: 12, height: 12)
                            Text("REC").font(.subheadline.weight(.bold))
                            Text(elapsed(from: start, to: context.date))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(Theme.ink)
                    }
                } else {
                    HStack(spacing: 8) {
                        Circle().fill(camera.status == .running ? Theme.success : Theme.secondary).frame(width: 10, height: 10)
                        Text(camera.status == .running ? "Ready" : "Camera off")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                }
            }

            Spacer()

            Menu {
                Picker("Position", selection: $position) {
                    ForEach(PlayerPosition.allCases) { Text($0.rawValue).tag($0) }
                }
            } label: {
                GlassPill {
                    Text(position.rawValue)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .disabled(camera.isRecording)

            GlassPill {
                HStack(spacing: 14) {
                    Button { camera.flipCamera() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .accessibilityLabel("Flip camera")
                    .disabled(camera.isRecording)
                    Rectangle().fill(Theme.hairline).frame(width: 1, height: 22)
                    Button { camera.toggleFPS() } label: {
                        Text("\(camera.fps) fps")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                    }
                    .disabled(camera.isRecording)
                }
            }
        }
    }

    // MARK: Control panel

    private var controlPanel: some View {
        VStack(spacing: 14) {
            Capsule().fill(Theme.hairline).frame(width: 36, height: 5)

            PillSegmented(options: OverlayMode.allCases, selection: $overlayMode, title: { $0.rawValue })

            HStack {
                Button {
                    if let play = store.sortedPlays.first { store.open(play) } else { store.selectedTab = .upload }
                } label: {
                    Image(systemName: "photo.on.rectangle")
                        .font(.title3)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 60, height: 60)
                        .background(Theme.chip, in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Latest analysis")

                Spacer()

                RecordButton(isRecording: camera.isRecording, isBusy: camera.isFinishing) {
                    toggleRecording()
                }
                .disabled(camera.status != .running || camera.isFinishing)

                Spacer()

                Button { showCalibration = true } label: {
                    Image(systemName: "ruler")
                        .font(.title3)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 60, height: 60)
                        .background(Theme.chip, in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Field calibration")
                .disabled(camera.isRecording)
            }
            .padding(.horizontal, 12)

            Text(camera.isFinishing ? "Rendering telemetry…" : (camera.isRecording ? "Tap to end recording" : "Tap to start recording"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .contentTransition(.opacity)

            HStack(spacing: 0) {
                Button { showCalibration = true } label: {
                    StatusDot(isOn: store.calibration.isConfirmed, onText: "Field calibrated", offText: "Calibrate field")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 22)
                StatusDot(isOn: camera.isPlayerLocked, onText: "Player locked", offText: "Finding player")
                    .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 12)
            .background(Theme.chip.opacity(0.7), in: .capsule)
        }
        .padding(16)
        .padding(.bottom, 4)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
                .fill(.white)
                .shadow(color: .black.opacity(0.1), radius: 16, y: -4)
                .ignoresSafeArea(edges: .bottom)
        )
        .sensoryFeedback(.impact(weight: .medium), trigger: recordTrigger)
    }

    private func toggleRecording() {
        recordTrigger += 1
        if camera.isRecording {
            Task { await finishRecording() }
        } else {
            camera.startRecording()
        }
    }

    private func finishRecording() async {
        guard let result = await camera.finishRecording() else {
            errorMessage = "The clip couldn't be saved. Try recording again."
            return
        }
        let calibration = store.calibration
        let aspect = result.frameSize.height / max(result.frameSize.width, 1)
        let geometry = TelemetryEngine.Geometry(yardsAcross: calibration.yardsAcross, aspect: aspect, downfieldSign: calibration.downfieldSign)
        let (metrics, insights) = TelemetryEngine.analyze(samples: result.samples, geometry: geometry, position: position)
        let formatter = Date.FormatStyle().month(.abbreviated).day().hour().minute()
        let play = Play(
            title: "\(position.rawValue) rep · \(Date.now.formatted(formatter))",
            position: position,
            date: .now,
            source: .recorded,
            videoFileName: result.url.lastPathComponent,
            duration: result.duration,
            frameWidth: result.frameSize.width,
            frameHeight: result.frameSize.height,
            yardsAcross: calibration.yardsAcross,
            downfieldSign: calibration.downfieldSign,
            samples: result.samples,
            metrics: metrics,
            insights: insights
        )
        store.add(play)
        store.open(play)
    }

    private func elapsed(from start: Date, to now: Date) -> String {
        let s = Int(now.timeIntervalSince(start))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

struct RecordButton: View {
    let isRecording: Bool
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 92, height: 92)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 14, y: 6)
                if isBusy {
                    ProgressView().tint(.white).controlSize(.large)
                } else {
                    RoundedRectangle(cornerRadius: isRecording ? 8 : 30)
                        .fill(.white)
                        .frame(width: isRecording ? 32 : 30, height: isRecording ? 32 : 30)
                        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isRecording)
                }
            }
            .overlay {
                if isRecording {
                    Circle()
                        .stroke(Theme.accent.opacity(0.3), lineWidth: 6)
                        .frame(width: 106, height: 106)
                        .phaseAnimator([1.0, 1.08]) { view, scale in
                            view.scaleEffect(scale)
                        } animation: { _ in .easeInOut(duration: 0.8) }
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }
}

struct CameraMessage: View {
    let symbol: String
    let title: String
    let message: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        ZStack {
            Theme.canvas
            VStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 72, height: 72)
                    .background(Theme.accentSoft, in: .circle)
                Text(title).font(.title3.weight(.bold)).foregroundStyle(Theme.ink)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(width: 200)
                        .padding(.top, 6)
                }
            }
            .padding(.bottom, 200)
        }
    }
}
