import AVFoundation
import CoreGraphics
import Vision

nonisolated enum CaptureMode: Sendable {
    case player
    case throwArc
}

nonisolated struct PlayerFrameUpdate: Sendable {
    var box: CGRect?
    var trail: [TelemetrySample]
    var frameSize: CGSize
    var recordingSamples: Int
}

nonisolated struct ArcUpdate: Sendable {
    var points: [CGPoint]
    var frameSize: CGSize
}

nonisolated struct DetectedThrow: Sendable {
    var velocityMph: Double
    var airTime: Double
    var distanceYds: Double
    var arcHeightYds: Double
    var points: [CGPoint]
}

nonisolated struct RecordingResult: Sendable {
    var url: URL
    var samples: [TelemetrySample]
    var duration: Double
    var frameSize: CGSize
}

nonisolated enum CaptureSetupResult: Sendable {
    case ready(rotation: CGFloat, isFront: Bool, fps: Int)
    case unauthorized
    case noDevice
    case failed(String)
}

/// Owns the AVCaptureSession, the Vision pipelines and the movie writer. All mutable state lives on `videoQueue`
/// except session configuration, which lives on `sessionQueue`.
nonisolated final class CaptureEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "gamefilm.session")
    private let videoQueue = DispatchQueue(label: "gamefilm.video", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private var currentInput: AVCaptureDeviceInput?
    private var isConfigured = false

    var onPlayerUpdate: (@Sendable (PlayerFrameUpdate) -> Void)?
    var onArcUpdate: (@Sendable (ArcUpdate) -> Void)?
    var onThrow: (@Sendable (DetectedThrow) -> Void)?

    // videoQueue state
    private var mode: CaptureMode = .player
    private var yardsAcross: Double = 25
    private var frameCounter = 0
    private var trail: [TelemetrySample] = []
    private var lastBox: CGRect?
    private var lastSeen: Double = 0
    private var lockPoint: CGPoint?
    private var smoothed: CGPoint?

    private var writer: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var writerURL: URL?
    private var recordStart: CMTime?
    private var recordingSamples: [TelemetrySample] = []
    private var pendingRecording = false
    private var lastFrameSize: CGSize = .zero
    private var lastPTS: Double = 0

    private lazy var humanRequest: VNDetectHumanRectanglesRequest = {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        return request
    }()

    private var trajectoryRequest: VNDetectTrajectoriesRequest?
    private var arcs: [UUID: (points: [CGPoint], start: Double, lastSeen: Double)] = [:]

    // MARK: Session

    func configure(preferFront: Bool, fps: Int, completion: @escaping @Sendable (CaptureSetupResult) -> Void) {
        sessionQueue.async { [self] in
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                completion(self.setupSession(preferFront: preferFront, fps: fps))
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    self.sessionQueue.async {
                        completion(granted ? self.setupSession(preferFront: preferFront, fps: fps) : .unauthorized)
                    }
                }
            default:
                completion(.unauthorized)
            }
        }
    }

    private func findDevice(preferFront: Bool) -> AVCaptureDevice? {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(iOS 17.0, *) { types.append(.external) }
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
        let wanted: AVCaptureDevice.Position = preferFront ? .front : .back
        return devices.first { $0.position == wanted } ?? devices.first
    }

    private func setupSession(preferFront: Bool, fps: Int) -> CaptureSetupResult {
        guard let device = findDevice(preferFront: preferFront) else { return .noDevice }
        session.beginConfiguration()
        session.sessionPreset = .high
        if let current = currentInput { session.removeInput(current) }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                return .failed("Camera input unavailable")
            }
            session.addInput(input)
            currentInput = input
        } catch {
            session.commitConfiguration()
            return .failed("Couldn't open the camera")
        }
        if !isConfigured {
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
            if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            isConfigured = true
        }
        var isExternal = false
        if #available(iOS 17.0, *) { isExternal = device.deviceType == .external }
        let rotation: CGFloat = isExternal ? 0 : 90
        if let connection = videoOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(rotation) { connection.videoRotationAngle = rotation }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = device.position == .front
            }
        }
        session.commitConfiguration()
        let actualFPS = applyFrameRate(fps, to: device)
        if !session.isRunning { session.startRunning() }
        return .ready(rotation: rotation, isFront: device.position == .front, fps: actualFPS)
    }

    private func applyFrameRate(_ fps: Int, to device: AVCaptureDevice) -> Int {
        let target = Double(fps)
        let candidates = device.formats.filter { format in
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return dims.width <= 1920 && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= target }
        }
        guard let format = candidates.max(by: {
            CMVideoFormatDescriptionGetDimensions($0.formatDescription).width < CMVideoFormatDescriptionGetDimensions($1.formatDescription).width
        }) else {
            let current = device.activeVideoMaxFrameDuration
            return current.seconds > 0 ? Int((1 / current.seconds).rounded()) : 30
        }
        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            let duration = CMTime(value: 1, timescale: CMTimeScale(fps))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
            return fps
        } catch {
            return 30
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    // MARK: Controls

    func setMode(_ newMode: CaptureMode, yardsAcross: Double) {
        videoQueue.async { [self] in
            if mode != newMode {
                trail.removeAll()
                arcs.removeAll()
                lastBox = nil
                smoothed = nil
                trajectoryRequest = nil
            }
            mode = newMode
            self.yardsAcross = yardsAcross
        }
    }

    func lock(at point: CGPoint?) {
        videoQueue.async { [self] in
            lockPoint = point
            lastBox = nil
            smoothed = nil
            trail.removeAll()
        }
    }

    func startRecording(to url: URL) {
        videoQueue.async { [self] in
            writerURL = url
            recordingSamples.removeAll()
            recordStart = nil
            pendingRecording = true
            trail.removeAll()
        }
    }

    func stopRecording(completion: @escaping @Sendable (RecordingResult?) -> Void) {
        videoQueue.async { [self] in
            pendingRecording = false
            guard let writer, let writerInput, let url = writerURL, writer.status == .writing else {
                self.writer = nil
                self.writerInput = nil
                completion(nil)
                return
            }
            let samples = recordingSamples
            let size = lastFrameSize
            let duration = (recordStart.map { lastPTS - $0.seconds }) ?? 0
            writerInput.markAsFinished()
            self.writer = nil
            self.writerInput = nil
            writer.finishWriting {
                if writer.status == .completed {
                    completion(RecordingResult(url: url, samples: samples, duration: duration, frameSize: size))
                } else {
                    completion(nil)
                }
            }
        }
    }

    // MARK: Frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        lastFrameSize = size
        lastPTS = pts.seconds
        frameCounter += 1

        handleWriter(sampleBuffer: sampleBuffer, pts: pts, size: size)

        switch mode {
        case .player:
            if frameCounter % 2 == 0 { trackPlayer(pixelBuffer: pixelBuffer, pts: pts.seconds, size: size) }
        case .throwArc:
            trackArc(sampleBuffer: sampleBuffer, pts: pts.seconds, size: size)
        }
    }

    private func handleWriter(sampleBuffer: CMSampleBuffer, pts: CMTime, size: CGSize) {
        if pendingRecording && writer == nil, let url = writerURL {
            try? FileManager.default.removeItem(at: url)
            do {
                let newWriter = try AVAssetWriter(outputURL: url, fileType: .mov)
                let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                    AVVideoCodecKey: AVVideoCodecType.h264,
                    AVVideoWidthKey: Int(size.width),
                    AVVideoHeightKey: Int(size.height),
                ])
                input.expectsMediaDataInRealTime = true
                if newWriter.canAdd(input) { newWriter.add(input) }
                newWriter.startWriting()
                newWriter.startSession(atSourceTime: pts)
                writer = newWriter
                writerInput = input
                recordStart = pts
            } catch {
                pendingRecording = false
            }
        }
        if let writerInput, writer?.status == .writing, writerInput.isReadyForMoreMediaData {
            writerInput.append(sampleBuffer)
        }
    }

    private func trackPlayer(pixelBuffer: CVPixelBuffer, pts: Double, size: CGSize) {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        try? handler.perform([humanRequest])
        let boxes: [CGRect] = (humanRequest.results ?? []).map { obs in
            let r = obs.boundingBox
            return CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
        }

        var chosen: CGRect?
        if let lockPoint {
            chosen = boxes.min { distance($0.center, lockPoint) < distance($1.center, lockPoint) }
            if let c = chosen, distance(c.center, lockPoint) > 0.3 { chosen = nil }
            if chosen != nil { self.lockPoint = nil }
        } else if let lastBox {
            chosen = boxes.min { distance($0.center, lastBox.center) < distance($1.center, lastBox.center) }
            if let c = chosen, distance(c.center, lastBox.center) > 0.22 { chosen = nil }
        } else {
            chosen = boxes.max { $0.width * $0.height < $1.width * $1.height }
        }

        if let box = chosen {
            lastBox = box
            lastSeen = pts
            let feet = CGPoint(x: box.midX, y: box.maxY)
            let s = smoothed.map { CGPoint(x: $0.x * 0.45 + feet.x * 0.55, y: $0.y * 0.45 + feet.y * 0.55) } ?? feet
            smoothed = s
            trail.append(TelemetrySample(t: pts, x: s.x, y: s.y))
            if let start = recordStart, writer != nil {
                recordingSamples.append(TelemetrySample(t: pts - start.seconds, x: s.x, y: s.y))
            }
        } else if pts - lastSeen > 0.6 {
            lastBox = nil
            smoothed = nil
        }

        let window: Double = writer != nil ? 12 : 2.5
        if let last = trail.last { trail.removeAll { $0.t < last.t - window } }

        let update = PlayerFrameUpdate(
            box: lastBox, trail: lastBox == nil && writer == nil ? [] : trail,
            frameSize: size, recordingSamples: recordingSamples.count
        )
        onPlayerUpdate?(update)
    }

    private func trackArc(sampleBuffer: CMSampleBuffer, pts: Double, size: CGSize) {
        if trajectoryRequest == nil {
            let request = VNDetectTrajectoriesRequest(frameAnalysisSpacing: .zero, trajectoryLength: 8)
            request.objectMinimumNormalizedRadius = 0.002
            request.objectMaximumNormalizedRadius = 0.04
            trajectoryRequest = request
        }
        guard let request = trajectoryRequest else { return }
        let handler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .up, options: [:])
        try? handler.perform([request])

        for obs in request.results ?? [] where obs.confidence >= 0.85 {
            let pts2 = obs.projectedPoints.map { CGPoint(x: $0.x, y: 1 - $0.y) }
            if var existing = arcs[obs.uuid] {
                existing.points = mergedPoints(existing.points, obs.detectedPoints.map { CGPoint(x: $0.x, y: 1 - $0.y) }, projected: pts2)
                existing.lastSeen = pts
                arcs[obs.uuid] = existing
            } else {
                let detected = obs.detectedPoints.map { CGPoint(x: $0.x, y: 1 - $0.y) }
                arcs[obs.uuid] = (detected.isEmpty ? pts2 : detected, obs.timeRange.start.seconds, pts)
            }
        }

        var active: [CGPoint] = []
        for (id, arc) in arcs {
            if pts - arc.lastSeen > 0.45 {
                arcs.removeValue(forKey: id)
                finalize(arc: arc, size: size)
            } else if arc.points.count > active.count {
                active = arc.points
            }
        }
        onArcUpdate?(ArcUpdate(points: active, frameSize: size))
    }

    private func mergedPoints(_ existing: [CGPoint], _ detected: [CGPoint], projected: [CGPoint]) -> [CGPoint] {
        guard let newest = detected.last else { return existing }
        if let last = existing.last, distance(last, newest) < 0.002 { return existing }
        return existing + [newest]
    }

    private func finalize(arc: (points: [CGPoint], start: Double, lastSeen: Double), size: CGSize) {
        guard arc.points.count >= 6,
              let minX = arc.points.map(\.x).min(), let maxX = arc.points.map(\.x).max(),
              maxX - minX > 0.12 else { return }
        let aspect = size.height / max(size.width, 1)
        let span = Double(maxX - minX) * yardsAcross
        var path = 0.0
        for k in 0..<(arc.points.count - 1) {
            let dx = Double(arc.points[k + 1].x - arc.points[k].x) * yardsAcross
            let dy = Double(arc.points[k + 1].y - arc.points[k].y) * yardsAcross * aspect
            path += (dx * dx + dy * dy).squareRoot()
        }
        let airTime = max(arc.lastSeen - arc.start, 0.2)
        let mph = min(max(path / airTime * TelemetryEngine.yardsPerSecondToMph, 8), 75)
        let baseline = max(arc.points.first?.y ?? 0, arc.points.last?.y ?? 0)
        let peak = arc.points.map(\.y).min() ?? baseline
        let height = Double(baseline - peak) * yardsAcross * aspect
        onThrow?(DetectedThrow(velocityMph: mph, airTime: airTime, distanceYds: span, arcHeightYds: height, points: arc.points))
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}

nonisolated extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
