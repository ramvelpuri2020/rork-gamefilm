import AVFoundation
import Foundation

/// Compresses picked video to 720p (or lower when the source is smaller) before upload.
nonisolated enum VideoCompressor {
    enum CompressionError: LocalizedError {
        case noVideoTrack
        case failed

        var errorDescription: String? {
            switch self {
            case .noVideoTrack: "That file doesn't contain a video track."
            case .failed: "The clip couldn't be prepared for upload. Try another one."
            }
        }
    }

    @concurrent
    static func compress(url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CompressionError.noVideoTrack
        }
        let size = try await track.load(.naturalSize)
        let preset: String = max(size.width, size.height) > 720
            ? AVAssetExportPreset1280x720
            : AVAssetExportPreset640x480

        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("onboarding-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: output)

        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw CompressionError.failed
        }
        session.outputFileType = .mp4
        try await session.export(to: output, as: .mp4)
        return output
    }
}
