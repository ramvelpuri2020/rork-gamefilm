import Foundation

nonisolated enum PlayerPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case qb = "QB"
    case wr = "WR"
    case rb = "RB"
    case db = "DB"

    var id: String { rawValue }

    /// Top speed (mph) that maps to a perfect speed score for this position.
    var eliteSpeed: Double {
        switch self {
        case .qb: 19
        case .wr: 22
        case .rb: 21.5
        case .db: 21.5
        }
    }
}

nonisolated enum PlaySource: String, Codable, Sendable {
    case recorded
    case uploaded
    case sample
}

/// One tracked position of the athlete's feet, normalized to the frame with a top-left origin.
nonisolated struct TelemetrySample: Codable, Hashable, Sendable {
    var t: Double
    var x: Double
    var y: Double
}

nonisolated struct PlayMetrics: Codable, Hashable, Sendable {
    var topSpeedMph: Double
    var topSpeedTime: Double
    var routeDepthYds: Double
    var breakTime: Double?
    var breakDuration: Double?
    var breakX: Double?
    var breakY: Double?
    var drift: Double
    var distanceYds: Double
    var score: Int
    var headline: String

    static let empty = PlayMetrics(
        topSpeedMph: 0, topSpeedTime: 0, routeDepthYds: 0, breakTime: nil, breakDuration: nil,
        breakX: nil, breakY: nil, drift: 0, distanceYds: 0, score: 0, headline: "No movement tracked"
    )
}

nonisolated enum InsightKind: String, Codable, Sendable {
    case target
    case speed
    case drift
    case breakCut
    case info

    var symbol: String {
        switch self {
        case .target: "scope"
        case .speed: "bolt.fill"
        case .drift: "chart.line.uptrend.xyaxis"
        case .breakCut: "arrow.turn.up.right"
        case .info: "info.circle"
        }
    }
}

nonisolated struct Insight: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var kind: InsightKind
    var text: String
    var time: Double
}

nonisolated struct Play: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var title: String
    var position: PlayerPosition
    var date: Date
    var source: PlaySource
    var videoFileName: String?
    var duration: Double
    /// Oriented display size of the source frames.
    var frameWidth: Double
    var frameHeight: Double
    /// How many yards of field the frame spans horizontally (field calibration).
    var yardsAcross: Double
    /// +1 when downfield is to the right of the frame, -1 when to the left.
    var downfieldSign: Double
    var samples: [TelemetrySample]
    var metrics: PlayMetrics
    var insights: [Insight]

    var aspect: Double { frameHeight / max(frameWidth, 1) }
}

nonisolated enum ThrowResult: String, Codable, Sendable {
    case pending
    case complete
    case incomplete
}

nonisolated struct ThrowRecord: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var number: Int
    var date: Date
    var velocityMph: Double
    var airTime: Double
    var distanceYds: Double
    var arcHeightYds: Double
    var result: ThrowResult

    var depthLabel: String {
        switch distanceYds {
        case ..<10: "Short"
        case ..<20: "Intermediate"
        default: "Deep"
        }
    }
}

nonisolated struct FieldCalibration: Codable, Hashable, Sendable {
    var yardsAcross: Double = 25
    var downfieldRight: Bool = true
    var isConfirmed: Bool = false

    var downfieldSign: Double { downfieldRight ? 1 : -1 }
}
