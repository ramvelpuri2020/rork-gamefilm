import AVFoundation
import CoreTransferable
import ImageIO
import UniformTypeIdentifiers
import Vision

nonisolated struct ProcessedClip: Sendable {
    var samples: [TelemetrySample]
    var duration: Double
    var displaySize: CGSize
}

nonisolated enum ClipError: LocalizedError {
    case noVideoTrack
    case unreadable

    var errorDescription: String? {
        switch self {
        case .noVideoTrack: "That file doesn't contain a video track."
        case .unreadable: "We couldn't read that clip. Try a different video."
        }
    }
}

/// Offline version of the live pipeline: reads every frame of an uploaded clip, isolates the player and builds telemetry samples.
nonisolated enum ClipProcessor {
    static let maxSeconds: Double = 90

    @concurrent static func process(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> ProcessedClip {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ClipError.noVideoTrack }
        let (naturalSize, transform, frameRate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let oriented = naturalSize.applying(transform)
        let displaySize = CGSize(width: abs(oriented.width), height: abs(oriented.height))
        let orientation = orientationFor(transform)

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw ClipError.unreadable
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw ClipError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw ClipError.unreadable }

        let step = max(1, Int((Double(frameRate) / 15).rounded()))
        let limit = min(duration, maxSeconds)
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false

        var samples: [TelemetrySample] = []
        var lastBox: CGRect?
        var smoothed: CGPoint?
        var frameIndex = 0
        var startTime: Double?

        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let pts = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            if startTime == nil { startTime = pts }
            let t = pts - (startTime ?? 0)
            if t > limit { break }
            defer { frameIndex += 1 }
            guard frameIndex % step == 0, let pixelBuffer = CMSampleBufferGetImageBuffer(buffer) else { continue }

            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:])
            try? handler.perform([request])
            let boxes: [CGRect] = (request.results ?? []).map {
                CGRect(x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY, width: $0.boundingBox.width, height: $0.boundingBox.height)
            }
            let chosen: CGRect?
            if let lastBox {
                chosen = boxes.min { hypot($0.midX - lastBox.midX, $0.midY - lastBox.midY) < hypot($1.midX - lastBox.midX, $1.midY - lastBox.midY) }
                    .flatMap { hypot($0.midX - lastBox.midX, $0.midY - lastBox.midY) < 0.25 ? $0 : nil }
            } else {
                chosen = boxes.max { $0.width * $0.height < $1.width * $1.height }
            }
            if let box = chosen {
                lastBox = box
                let feet = CGPoint(x: box.midX, y: box.maxY)
                let s = smoothed.map { CGPoint(x: $0.x * 0.4 + feet.x * 0.6, y: $0.y * 0.4 + feet.y * 0.6) } ?? feet
                smoothed = s
                samples.append(TelemetrySample(t: t, x: s.x, y: s.y))
            }
            if frameIndex % (step * 4) == 0 {
                progress(min(t / max(limit, 0.1), 1))
            }
        }
        reader.cancelReading()
        progress(1)
        return ProcessedClip(samples: samples, duration: limit, displaySize: displaySize)
    }

    private static func orientationFor(_ t: CGAffineTransform) -> CGImagePropertyOrientation {
        let angle = atan2(t.b, t.a) * 180 / .pi
        switch angle {
        case 80...100: return .right
        case -100...(-80): return .left
        case 170...180, -180...(-170): return .down
        default: return .up
        }
    }
}

/// Transferable wrapper so PhotosPicker can hand us a movie file on disk.
nonisolated struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let destination = PlayStore.clipsURL.appendingPathComponent("upload-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: destination)
            return PickedMovie(url: destination)
        }
    }
}
