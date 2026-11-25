import Foundation

/// Wire format for the `plays` table.
nonisolated struct PlayRow: Codable, Sendable {
    let id: UUID
    let userId: String
    let title: String
    let position: String
    let playedAt: Date
    let source: String
    let videoFileName: String?
    let videoUploaded: Bool
    let duration: Double
    let frameWidth: Double
    let frameHeight: Double
    let yardsAcross: Double
    let downfieldSign: Double
    let samples: [TelemetrySample]
    let metrics: PlayMetrics
    let insights: [Insight]
    let aiInsights: AIInsightResult?
    let aiScore: Int?
    let deleted: Bool
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title, position, source, duration, samples, metrics, insights, deleted
        case userId = "user_id"
        case playedAt = "played_at"
        case videoFileName = "video_file_name"
        case videoUploaded = "video_uploaded"
        case frameWidth = "frame_width"
        case frameHeight = "frame_height"
        case yardsAcross = "yards_across"
        case downfieldSign = "downfield_sign"
        case updatedAt = "updated_at"
        case aiInsights = "ai_insights"
        case aiScore = "ai_score"
    }

    init(play: Play, userId: String) {
        id = play.id
        self.userId = userId
        title = play.title
        position = play.position.rawValue
        playedAt = play.date
        source = play.source.rawValue
        videoFileName = play.videoFileName
        videoUploaded = play.videoUploaded
        duration = play.duration
        frameWidth = play.frameWidth
        frameHeight = play.frameHeight
        yardsAcross = play.yardsAcross
        downfieldSign = play.downfieldSign
        samples = play.samples
        metrics = play.metrics
        insights = play.insights
        aiInsights = play.aiInsights
        aiScore = play.aiScore
        deleted = false
        updatedAt = play.updatedAt
    }

    init(tombstone id: UUID, userId: String, title: String, position: PlayerPosition, date: Date) {
        self.id = id
        self.userId = userId
        self.title = title
        self.position = position.rawValue
        playedAt = date
        source = PlaySource.recorded.rawValue
        videoFileName = nil
        videoUploaded = false
        duration = 0
        frameWidth = 1920
        frameHeight = 1080
        yardsAcross = 25
        downfieldSign = 1
        samples = []
        metrics = .empty
        insights = []
        aiInsights = nil
        aiScore = nil
        deleted = true
        updatedAt = Date()
    }

    var play: Play {
        Play(
            id: id,
            title: title,
            position: PlayerPosition(rawValue: position) ?? .wr,
            date: playedAt,
            source: PlaySource(rawValue: source) ?? .recorded,
            videoFileName: videoFileName,
            duration: duration,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            yardsAcross: yardsAcross,
            downfieldSign: downfieldSign,
            samples: samples,
            metrics: metrics,
            insights: insights,
            updatedAt: updatedAt,
            needsUpload: false,
            videoUploaded: videoUploaded,
            aiInsights: aiInsights,
            aiScore: aiScore
        )
    }
}

/// Wire format for the `throws` table.
nonisolated struct ThrowCloudRow: Codable, Sendable {
    let id: UUID
    let userId: String
    let number: Int
    let thrownAt: Date
    let velocityMph: Double
    let airTime: Double
    let distanceYds: Double
    let arcHeightYds: Double
    let result: String
    let deleted: Bool
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, number, result, deleted
        case userId = "user_id"
        case thrownAt = "thrown_at"
        case velocityMph = "velocity_mph"
        case airTime = "air_time"
        case distanceYds = "distance_yds"
        case arcHeightYds = "arc_height_yds"
        case updatedAt = "updated_at"
    }

    init(record: ThrowRecord, userId: String) {
        id = record.id
        self.userId = userId
        number = record.number
        thrownAt = record.date
        velocityMph = record.velocityMph
        airTime = record.airTime
        distanceYds = record.distanceYds
        arcHeightYds = record.arcHeightYds
        result = record.result.rawValue
        deleted = false
        updatedAt = record.updatedAt
    }

    init(tombstone id: UUID, userId: String) {
        self.id = id
        self.userId = userId
        number = 0
        thrownAt = Date()
        velocityMph = 0
        airTime = 0
        distanceYds = 0
        arcHeightYds = 0
        result = ThrowResult.pending.rawValue
        deleted = true
        updatedAt = Date()
    }

    var record: ThrowRecord {
        ThrowRecord(
            id: id, number: number, date: thrownAt, velocityMph: velocityMph, airTime: airTime,
            distanceYds: distanceYds, arcHeightYds: arcHeightYds,
            result: ThrowResult(rawValue: result) ?? .pending, updatedAt: updatedAt, needsUpload: false
        )
    }
}

/// Wire format for the `profiles` table.
nonisolated struct ProfileRow: Codable, Sendable {
    let id: String
    let email: String?
    let name: String?
    let avatarUrl: String?
    let position: String?
    let yardsAcross: Double
    let downfieldRight: Bool
    let calibrationConfirmed: Bool
    let dailyGoal: Int
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, email, name, position
        case avatarUrl = "avatar_url"
        case yardsAcross = "yards_across"
        case downfieldRight = "downfield_right"
        case calibrationConfirmed = "calibration_confirmed"
        case dailyGoal = "daily_goal"
        case updatedAt = "updated_at"
    }

    var calibration: FieldCalibration {
        FieldCalibration(yardsAcross: yardsAcross, downfieldRight: downfieldRight, isConfirmed: calibrationConfirmed)
    }
}

/// Wire format for the `daily_progress` table. `day` is an ISO calendar date (yyyy-MM-dd).
nonisolated struct DailyProgressRow: Codable, Sendable {
    let userId: String
    let day: String
    let reps: Int
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case day, reps
        case userId = "user_id"
        case updatedAt = "updated_at"
    }
}
