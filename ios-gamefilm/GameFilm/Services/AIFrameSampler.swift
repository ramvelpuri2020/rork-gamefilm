import AVFoundation
import Foundation
import UIKit

/// Sampled-frames fallback for AI analysis: 1 frame every 1–2 seconds,
/// downscaled and JPEG-compressed, capped. Used when the clip is too large to
/// send as inline video.
nonisolated enum AIFrameSampler {
    static let maxFrames = 30
    static let targetWidth: CGFloat = 768
    static let jpegQuality: CGFloat = 0.5

    struct SampleFrame: Sendable {
        var second: Int
        var jpeg: Data
    }

    @concurrent
    static func sample(url: URL, duration: Double) async throws -> [SampleFrame] {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: targetWidth, height: targetWidth * 2)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.4, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.4, preferredTimescale: 600)

        let count = min(maxFrames, max(1, Int(duration / 2.0)))
        let step = duration / Double(count)
        var frames: [SampleFrame] = []
        for index in 0..<count {
            try Task.checkCancellation()
            let time = CMTime(seconds: Double(index) * step, preferredTimescale: 600)
            if let (cg, _) = try? await generator.image(at: time) {
                let image = UIImage(cgImage: cg)
                if let jpeg = image.jpegData(compressionQuality: jpegQuality) {
                    frames.append(SampleFrame(second: Int((Double(index) * step).rounded()), jpeg: jpeg))
                }
            }
        }
        guard !frames.isEmpty else { throw ClipError.unreadable }
        return frames
    }
}
