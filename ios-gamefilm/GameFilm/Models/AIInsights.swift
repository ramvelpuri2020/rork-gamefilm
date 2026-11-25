import Foundation

/// Strict JSON the model must return. Decoded defensively: anything missing or
/// malformed degrades to a sensible default instead of failing the breakdown.
nonisolated struct AIInsightIssue: Codable, Hashable, Sendable {
    var title: String
    var detail: String
    var timestampSeconds: Double?

    nonisolated private enum Keys: String, CodingKey {
        case title, detail
        case timestampSeconds = "timestamp_seconds"
    }

    init(title: String, detail: String, timestampSeconds: Double? = nil) {
        self.title = title
        self.detail = detail
        self.timestampSeconds = timestampSeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? "Issue"
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? ""
        timestampSeconds = try? c.decodeIfPresent(Double.self, forKey: .timestampSeconds)
    }
}

nonisolated struct AIDrill: Codable, Hashable, Sendable {
    var name: String
    var why: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AIDrillKeys.self)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        why = (try? c.decodeIfPresent(String.self, forKey: .why)) ?? ""
    }

    nonisolated private enum AIDrillKeys: String, CodingKey {
        case name, why
    }
}

nonisolated struct AIInsightResult: Codable, Hashable, Sendable {
    var summary: String
    var strengths: [String]
    var issues: [AIInsightIssue]
    var drills: [AIDrill]
    var score: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AIKeys.self)
        summary = (try? c.decodeIfPresent(String.self, forKey: .summary)) ?? ""
        strengths = ((try? c.decodeIfPresent([String].self, forKey: .strengths)) ?? []).filter { !$0.isEmpty }
        issues = (try? c.decodeIfPresent([AIInsightIssue].self, forKey: .issues)) ?? []
        drills = (try? c.decodeIfPresent([AIDrill].self, forKey: .drills)) ?? []
        let raw = (try? c.decodeIfPresent(Double.self, forKey: .score)) ?? 0
        score = raw.isFinite ? max(0, min(100, Int(raw.rounded()))) : 0
    }

    nonisolated private enum AIKeys: String, CodingKey {
        case summary, strengths, issues, drills, score
    }
}
