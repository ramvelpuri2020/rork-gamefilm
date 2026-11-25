import AVFoundation
import Foundation
import PostgREST
import Supabase

/// Runs the AI insight pipeline for one finished breakdown:
/// job row → compress → upload → edge function → poll → save result.
/// The model/provider/key live in the `ai-insights` Edge Function only.
nonisolated enum AIInsightService {
    /// Poll budget: the model call usually takes 15–40 s.
    static let pollTimeout: TimeInterval = 240

    enum AIError: LocalizedError {
        case signedOut
        case quota
        case rateLimited
        case timedOut
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .signedOut: "Sign in to get AI insights."
            case .quota: "The free plan includes 1 AI analysis. Upgrade to Game Film Pro for unlimited."
            case .rateLimited: "Too many analyses this hour. Try again a little later."
            case .timedOut: "The analysis took too long. Try again."
            case .failed(let message): message
            }
        }
    }

    private struct JobRow: Codable {
        let id: UUID
        let status: String
        let result: AIInsightResult?
        let error: String?
    }

    /// Wire format for the edge function call.
    private struct AISampleFrame: Codable {
        let second: Int
        let jpegB64: String

        enum CodingKeys: String, CodingKey {
            case second
            case jpegB64 = "jpeg_b64"
        }
    }

    private struct AIRequestPayload: Codable {
        let jobID: String
        let playID: String
        let videoURL: String
        let metrics: [String: String]
        let context: [String: String]
        var frames: [AISampleFrame]?

        enum CodingKeys: String, CodingKey {
            case jobID = "job_id"
            case playID = "play_id"
            case videoURL = "video_url"
            case metrics, context, frames
        }
    }

    /// Full pipeline for one play. Progress strings drive the friendly step UI.
    /// Retries once automatically on any failure before surfacing the error.
    static func run(for play: Play, sourceURL: URL, progress: @escaping @Sendable (String) -> Void) async throws -> AIInsightResult {
        do {
            return try await attempt(for: play, sourceURL: sourceURL, progress: progress)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            progress("Retrying…")
            return try await attempt(for: play, sourceURL: sourceURL, progress: progress)
        }
    }

    private static func attempt(for play: Play, sourceURL: URL, progress: @escaping @Sendable (String) -> Void) async throws -> AIInsightResult {
        guard let token = AuthManager.shared.getAccessToken(), let userID = AuthManager.shared.user?.id else {
            throw AIError.signedOut
        }

        // 1. Job row first, so the edge function and the app agree on the work.
        let job: JobRow = try await supabase.database
            .from("ai_insight_jobs")
            .insert(["play_id": play.id.uuidString, "user_id": userID])
            .select("id, status, result, error")
            .single()
            .execute()
            .value

        // 2. Compress (audio stripped, trimmed, ≤720p) — original file untouched.
        progress("Compressing film")
        let compressed = try await VideoCompressor.compressForAI(url: sourceURL) { fraction in
            progress("Compressing film · \(Int(fraction * 100))%")
        }
        defer { try? FileManager.default.removeItem(at: compressed) }

        // 3. Upload the private copy and hand the function a signed URL.
        let storagePath = "\(userID)/ai-\(job.id).mp4"
        progress("Uploading clip")
        let data = try Data(contentsOf: compressed)
        _ = try await supabase.storage.from("clips").upload(
            storagePath,
            data: data,
            options: FileOptions(contentType: "video/mp4", upsert: true)
        )
        let signedURL = try await supabase.storage.from("clips").createSignedURL(path: storagePath, expiresIn: 3600)

        // 4. Kick off the edge function without holding the request open; the
        //    job row is the source of truth. The function retries the model
        //    once and writes status/result/error back.
        var payload = AIRequestPayload(
            jobID: job.id.uuidString,
            playID: play.id.uuidString,
            videoURL: signedURL.absoluteString,
            metrics: Self.metricsPayload(for: play),
            context: Self.contextPayload()
        )
        // Fallback for oversized clips: send ordered sampled frames instead of video.
        if data.count > 18 * 1024 * 1024 {
            let frames = try await AIFrameSampler.sample(
                url: compressed,
                duration: min(play.duration, VideoCompressor.AI.maxSeconds)
            )
            payload.frames = frames.map { AISampleFrame(second: $0.second, jpegB64: $0.jpeg.base64EncodedString()) }
        }
        Task.detached(priority: .utility) {
            _ = try? await supabase.functions
                .invoke("ai-insights", options: FunctionInvokeOptions(body: payload))
        }

        // 5. Poll for the outcome with friendly steps while waiting.
        let started = Date()
        var lastStatus = "queued"
        while Date().timeIntervalSince(started) < pollTimeout {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(2))
            let row: JobRow = try await supabase.database
                .from("ai_insight_jobs")
                .select("id, status, result, error")
                .eq("id", value: job.id.uuidString)
                .single()
                .execute()
                .value
            if row.status != lastStatus {
                lastStatus = row.status
                if row.status == "processing" { progress("Reading the play") }
            }
            switch row.status {
            case "done":
                progress("Writing insights")
                if let result = row.result {
                    progress("Done")
                    return result
                }
                throw AIError.failed("The analysis came back malformed.")
            case "failed":
                switch row.error {
                case "free_limit": throw AIError.quota
                case "rate_limited": throw AIError.rateLimited
                default: throw AIError.failed("The analysis failed. Your stats breakdown is saved.")
                }
            default:
                if row.status == "processing" && lastStatus == "processing" {
                    progress("Analyzing your route")
                }
            }
        }
        throw AIError.timedOut
    }

    // MARK: Model input

    private static func metricsPayload(for play: Play) -> [String: String] {
        var payload: [String: String] = [
            "position": play.position.rawValue,
            "duration_s": String(format: "%.2f", play.duration),
            "top_speed_mph": String(format: "%.1f", play.metrics.topSpeedMph),
            "top_speed_time_s": String(format: "%.2f", play.metrics.topSpeedTime),
            "route_depth_yd": String(format: "%.1f", play.metrics.routeDepthYds),
            "drift_yd": String(format: "%.1f", play.metrics.drift),
            "distance_yd": String(format: "%.1f", play.metrics.distanceYds),
            "telemetry_score": String(play.metrics.score),
        ]
        if let breakTime = play.metrics.breakTime { payload["break_time_s"] = String(format: "%.2f", breakTime) }
        if let breakDuration = play.metrics.breakDuration { payload["break_duration_s"] = String(format: "%.2f", breakDuration) }
        return payload
    }

    private static func contextPayload() -> [String: String] {
        let state = OnboardingState()
        var context: [String: String] = [:]
        if let role = state.role { context["role"] = role.rawValue }
        if let position = state.position { context["position"] = position.rawValue }
        if let level = state.level { context["level"] = level.rawValue }
        if let goal = state.goal { context["goal"] = goal.rawValue }
        return context
    }

    /// Deletes AI temp copies older than 24h. Call once at launch.
    nonisolated static func cleanupTempFiles() {
        VideoCompressor.cleanupOldAITempFiles()
    }
}
