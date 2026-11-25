import AVFoundation
import CoreMedia
import Foundation

/// Compresses picked video to 720p (or lower when the source is smaller) before upload.
nonisolated enum VideoCompressor {
    // Tunables for the AI-analysis copy. Easy to change without touching the flow.
    nonisolated enum AI {
        static let maxHeight: CGFloat = 720
        static let maxSeconds: Double = 60
        static let maxBytes = 20 * 1024 * 1024
    }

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

    /// Compressed, trimmed, audio-free copy for AI analysis. The original clip is
    /// never touched: the copy lands in the AI temp folder and is deleted by the
    /// caller once the insight result is saved.
    @concurrent
    static func compressForAI(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CompressionError.noVideoTrack
        }
        let duration = try await asset.load(.duration).seconds

        // Trim to the cap and drop the audio track via a composition.
        let composition = AVMutableComposition()
        if let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let clipDuration = CMTime(seconds: min(duration, AI.maxSeconds), preferredTimescale: 600)
            try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: clipDuration), of: track, at: .zero)
        }

        let output = aiTempDirectory.appendingPathComponent("ai-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: output)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset1280x720) else {
            throw CompressionError.failed
        }
        session.outputFileType = .mp4
        session.fileLengthLimit = Int64(AI.maxBytes)

        let watcher = Task {
            while !Task.isCancelled {
                progress(Double(min(max(session.progress, 0), 1)))
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        defer { watcher.cancel() }
        try await session.export(to: output, as: .mp4)
        progress(1)
        return output
    }

    /// Where AI-analysis temp copies live; cleaned up automatically after 24h.
    nonisolated static var aiTempDirectory: URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ai-clips")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Removes AI temp copies older than 24 hours (crashed or abandoned jobs).
    nonisolated static func cleanupOldAITempFiles() {
        let cutoff = Date.now.addingTimeInterval(-24 * 3600)
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: aiTempDirectory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for file in files {
            if let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, modified < cutoff {
                try? fm.removeItem(at: file)
            }
        }
    }
}
