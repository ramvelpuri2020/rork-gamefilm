import AVFoundation
import Foundation
import Observation

enum CameraStatus: Equatable {
    case idle
    case running
    case unauthorized
    case noDevice
    case failed(String)
}

/// Main-actor façade over `CaptureEngine` that the camera screens observe.
@Observable
final class CameraModel {
    let engine = CaptureEngine()

    var status: CameraStatus = .idle
    var rotation: CGFloat = 90
    var isFront = false
    var fps = 60
    var frameSize: CGSize = CGSize(width: 1080, height: 1920)

    var playerBox: CGRect?
    var trail: [TelemetrySample] = []
    var liveSpeed: Double = 0
    var liveDepth: Double = 0
    var isRecording = false
    var isFinishing = false
    var recordingStartedAt: Date?

    var arcPoints: [CGPoint] = []
    var lastDetectedThrow: DetectedThrow?
    var throwCounter = 0

    private var activeMode: CaptureMode = .player
    private var yardsAcross: Double = 25
    private var downfieldSign: Double = 1
    private var displayedTrail: [TelemetrySample] = []

    init() {
        engine.onPlayerUpdate = { [weak self] update in
            Task { @MainActor in self?.apply(update) }
        }
        engine.onArcUpdate = { [weak self] update in
            Task { @MainActor in
                self?.arcPoints = update.points
                self?.frameSize = update.frameSize
            }
        }
        engine.onThrow = { [weak self] detected in
            Task { @MainActor in
                self?.lastDetectedThrow = detected
                self?.throwCounter += 1
            }
        }
    }

    var isPlayerLocked: Bool { playerBox != nil }

    func start(mode: CaptureMode, calibration: FieldCalibration) {
        activeMode = mode
        yardsAcross = calibration.yardsAcross
        downfieldSign = calibration.downfieldSign
        engine.setMode(mode, yardsAcross: calibration.yardsAcross)
        trail = []
        arcPoints = []
        playerBox = nil
        if status == .running { return }
        engine.configure(preferFront: isFront, fps: fps) { [weak self] result in
            Task { @MainActor in self?.handle(result) }
        }
    }

    func updateCalibration(_ calibration: FieldCalibration) {
        yardsAcross = calibration.yardsAcross
        downfieldSign = calibration.downfieldSign
        engine.setMode(activeMode, yardsAcross: calibration.yardsAcross)
    }

    func stop() {
        if isRecording { cancelRecording() }
        engine.stop()
        status = .idle
        playerBox = nil
        trail = []
        arcPoints = []
    }

    func flipCamera() {
        isFront.toggle()
        engine.configure(preferFront: isFront, fps: fps) { [weak self] result in
            Task { @MainActor in self?.handle(result) }
        }
    }

    func toggleFPS() {
        fps = fps == 60 ? 30 : 60
        engine.configure(preferFront: isFront, fps: fps) { [weak self] result in
            Task { @MainActor in self?.handle(result) }
        }
    }

    func lock(at normalized: CGPoint) {
        engine.lock(at: normalized)
    }

    private func handle(_ result: CaptureSetupResult) {
        switch result {
        case let .ready(rotation, isFront, fps):
            self.rotation = rotation
            self.isFront = isFront
            self.fps = fps
            status = .running
        case .unauthorized:
            status = .unauthorized
        case .noDevice:
            status = .noDevice
        case let .failed(message):
            status = .failed(message)
        }
    }

    private func apply(_ update: PlayerFrameUpdate) {
        frameSize = update.frameSize
        playerBox = update.box
        trail = update.trail
        let geometry = TelemetryEngine.Geometry(
            yardsAcross: yardsAcross,
            aspect: update.frameSize.height / max(update.frameSize.width, 1),
            downfieldSign: downfieldSign
        )
        let speed = TelemetryEngine.liveSpeed(update.trail, geometry: geometry)
        liveSpeed = liveSpeed * 0.6 + speed * 0.4
        liveDepth = TelemetryEngine.depth(update.trail, geometry: geometry)
    }

    // MARK: Recording

    func startRecording() {
        let url = PlayStore.clipsURL.appendingPathComponent("rec-\(UUID().uuidString).mov")
        engine.startRecording(to: url)
        isRecording = true
        recordingStartedAt = .now
    }

    func cancelRecording() {
        engine.stopRecording { result in
            if let url = result?.url { try? FileManager.default.removeItem(at: url) }
        }
        isRecording = false
        recordingStartedAt = nil
    }

    func finishRecording() async -> RecordingResult? {
        isFinishing = true
        isRecording = false
        recordingStartedAt = nil
        let result: RecordingResult? = await withCheckedContinuation { continuation in
            engine.stopRecording { result in continuation.resume(returning: result) }
        }
        isFinishing = false
        return result
    }
}
