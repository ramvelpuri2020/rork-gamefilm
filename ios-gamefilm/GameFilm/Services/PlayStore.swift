import Foundation
import Observation

enum AppTab: Hashable {
    case upload
    case telemetry
    case liveQB
    case analysis
    case progress
}

/// Persisted state for plays, throws and field calibration.
@Observable
final class PlayStore {
    var plays: [Play] = []
    var throwRecords: [ThrowRecord] = []
    var calibration: FieldCalibration = FieldCalibration() {
        didSet {
            guard !isLoading, calibration != oldValue else { return }
            profileNeedsUpload = true
            save()
        }
    }
    var selectedPlayID: UUID?
    var selectedTab: AppTab = .upload

    /// Chosen position for the profile (set by Upload / future onboarding).
    var preferredPosition: PlayerPosition = .wr {
        didSet {
            guard !isLoading, preferredPosition != oldValue else { return }
            profileNeedsUpload = true
            save()
        }
    }

    // MARK: Sync bookkeeping

    var profileNeedsUpload = false
    var pendingPlayDeletes: [UUID] = []
    var pendingThrowDeletes: [UUID] = []
    var lastSyncAt: Date?
    /// Reps per day pulled from the cloud (yyyy-MM-dd), merged into streaks.
    var cloudDailyReps: [String: Int] = [:]

    /// Called after every local change so the sync engine can schedule a push.
    var onChange: (() -> Void)?

    nonisolated private struct Snapshot: Codable, Sendable {
        var plays: [Play]
        var throwRecords: [ThrowRecord]
        var calibration: FieldCalibration
        var preferredPosition: PlayerPosition?
        var profileNeedsUpload: Bool?
        var pendingPlayDeletes: [UUID]?
        var pendingThrowDeletes: [UUID]?
        var lastSyncAt: Date?
        var cloudDailyReps: [String: Int]?
    }

    private var isLoading = false

    init() {
        load()
    }

    var hasPendingChanges: Bool {
        profileNeedsUpload
            || !pendingPlayDeletes.isEmpty || !pendingThrowDeletes.isEmpty
            || plays.contains { $0.isCloudEligible && ($0.needsUpload || ($0.videoFileName != nil && !$0.videoUploaded)) }
            || throwRecords.contains { $0.isCloudEligible && $0.needsUpload }
    }

    nonisolated static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    nonisolated static var clipsURL: URL {
        let url = documentsURL.appendingPathComponent("Clips", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private var storeURL: URL { Self.documentsURL.appendingPathComponent("gamefilm.json") }

    var sortedPlays: [Play] { plays.sorted { $0.date > $1.date } }

    var selectedPlay: Play? {
        if let id = selectedPlayID, let play = plays.first(where: { $0.id == id }) { return play }
        return sortedPlays.first
    }

    func videoURL(for play: Play) -> URL? {
        guard let name = play.videoFileName else { return nil }
        let url = Self.clipsURL.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func add(_ play: Play) {
        var play = play
        play.updatedAt = Date()
        play.needsUpload = true
        plays.append(play)
        save()
    }

    /// Saves a finished AI insight result onto its play and syncs it.
    func updateAIInsights(playID: UUID, result: AIInsightResult) {
        guard let i = plays.firstIndex(where: { $0.id == playID }) else { return }
        plays[i].aiInsights = result
        plays[i].aiScore = result.score
        plays[i].updatedAt = Date()
        plays[i].needsUpload = true
        save()
    }

    /// Replaces a play in place without touching sync flags (used by the sync engine).
    func replaceFromCloud(_ play: Play) {
        if let i = plays.firstIndex(where: { $0.id == play.id }) {
            plays[i] = play
        } else {
            plays.append(play)
        }
        save(notify: false)
    }

    func removeFromCloud(playID: UUID) {
        if let play = plays.first(where: { $0.id == playID }), let url = videoURL(for: play) {
            try? FileManager.default.removeItem(at: url)
        }
        plays.removeAll { $0.id == playID }
        if selectedPlayID == playID { selectedPlayID = nil }
        save(notify: false)
    }

    func markUploaded(playIDs: [UUID], videoUploadedIDs: [UUID] = []) {
        for i in plays.indices {
            if playIDs.contains(plays[i].id) { plays[i].needsUpload = false }
            if videoUploadedIDs.contains(plays[i].id) { plays[i].videoUploaded = true }
        }
        save(notify: false)
    }

    func replaceFromCloud(_ record: ThrowRecord) {
        if let i = throwRecords.firstIndex(where: { $0.id == record.id }) {
            throwRecords[i] = record
        } else {
            throwRecords.append(record)
        }
        save(notify: false)
    }

    func removeFromCloud(throwID: UUID) {
        throwRecords.removeAll { $0.id == throwID }
        save(notify: false)
    }

    func markUploaded(throwIDs: [UUID]) {
        for i in throwRecords.indices where throwIDs.contains(throwRecords[i].id) {
            throwRecords[i].needsUpload = false
        }
        save(notify: false)
    }

    func clearPendingDeletes(playIDs: [UUID], throwIDs: [UUID]) {
        pendingPlayDeletes.removeAll { playIDs.contains($0) }
        pendingThrowDeletes.removeAll { throwIDs.contains($0) }
        save(notify: false)
    }

    func applyCloudCalibration(_ remote: FieldCalibration, position: PlayerPosition?) {
        isLoading = true
        calibration = remote
        if let position { preferredPosition = position }
        isLoading = false
        profileNeedsUpload = false
        save(notify: false)
    }

    func markProfileUploaded() {
        profileNeedsUpload = false
        save(notify: false)
    }

    func finishSync(at date: Date, dailyReps: [String: Int]) {
        lastSyncAt = date
        cloudDailyReps.merge(dailyReps) { _, new in new }
        save(notify: false)
    }

    /// Reps logged on a given day from local plays and throws.
    func localReps(on day: Date) -> Int {
        let cal = Calendar.current
        return plays.filter { $0.isCloudEligible && cal.isDate($0.date, inSameDayAs: day) }.count
            + throwRecords.filter { $0.isCloudEligible && cal.isDate($0.date, inSameDayAs: day) }.count
    }

    /// Wipes everything on device (used on sign out) and reseeds samples.
    func resetLocalData() {
        try? FileManager.default.removeItem(at: Self.clipsURL)
        try? FileManager.default.removeItem(at: storeURL)
        isLoading = true
        plays = []
        throwRecords = []
        calibration = FieldCalibration()
        preferredPosition = .wr
        profileNeedsUpload = false
        pendingPlayDeletes = []
        pendingThrowDeletes = []
        lastSyncAt = nil
        cloudDailyReps = [:]
        selectedPlayID = nil
        seedSamples()
        isLoading = false
        save(notify: false)
    }

    func open(_ play: Play) {
        selectedPlayID = play.id
        selectedTab = .analysis
    }

    func delete(_ play: Play) {
        if let url = videoURL(for: play) { try? FileManager.default.removeItem(at: url) }
        plays.removeAll { $0.id == play.id }
        if selectedPlayID == play.id { selectedPlayID = nil }
        if play.isCloudEligible { pendingPlayDeletes.append(play.id) }
        save()
    }

    func rename(_ play: Play, to title: String) {
        guard let i = plays.firstIndex(where: { $0.id == play.id }) else { return }
        plays[i].title = title
        plays[i].updatedAt = Date()
        plays[i].needsUpload = true
        save()
    }

    var hasSamples: Bool { plays.contains { $0.source == .sample } }

    func clearSamples() {
        plays.removeAll { $0.source == .sample }
        throwRecords.removeAll { $0.number < 0 }
        save()
    }

    // MARK: Throws

    var sortedThrows: [ThrowRecord] { throwRecords.sorted { $0.date > $1.date } }

    var nextThrowNumber: Int {
        let todays = throwRecords.filter { Calendar.current.isDateInToday($0.date) && $0.number > 0 }
        return (todays.map(\.number).max() ?? 0) + 1
    }

    func addThrow(_ record: ThrowRecord) {
        var record = record
        record.updatedAt = Date()
        record.needsUpload = true
        throwRecords.append(record)
        save()
    }

    func setResult(_ result: ThrowResult, for record: ThrowRecord) {
        guard let i = throwRecords.firstIndex(where: { $0.id == record.id }) else { return }
        throwRecords[i].result = result
        throwRecords[i].updatedAt = Date()
        throwRecords[i].needsUpload = true
        save()
    }

    func deleteThrow(_ record: ThrowRecord) {
        throwRecords.removeAll { $0.id == record.id }
        if record.isCloudEligible { pendingThrowDeletes.append(record.id) }
        save()
    }

    // MARK: Persistence

    private func save(notify: Bool = true) {
        guard !isLoading else { return }
        let snapshot = Snapshot(
            plays: plays, throwRecords: throwRecords, calibration: calibration,
            preferredPosition: preferredPosition, profileNeedsUpload: profileNeedsUpload,
            pendingPlayDeletes: pendingPlayDeletes, pendingThrowDeletes: pendingThrowDeletes,
            lastSyncAt: lastSyncAt, cloudDailyReps: cloudDailyReps
        )
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: storeURL, options: .atomic)
        } catch {
            print("GameFilm save failed: \(error.localizedDescription)")
        }
        if notify { onChange?() }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        if let data = try? Data(contentsOf: storeURL),
           let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
            plays = snapshot.plays
            throwRecords = snapshot.throwRecords
            calibration = snapshot.calibration
            preferredPosition = snapshot.preferredPosition ?? .wr
            profileNeedsUpload = snapshot.profileNeedsUpload ?? false
            pendingPlayDeletes = snapshot.pendingPlayDeletes ?? []
            pendingThrowDeletes = snapshot.pendingThrowDeletes ?? []
            lastSyncAt = snapshot.lastSyncAt
            cloudDailyReps = snapshot.cloudDailyReps ?? [:]
            return
        }
        seedSamples()
        isLoading = false
        save()
    }

    private func seedSamples() {
        let specs: [(String, PlayerPosition, Double, Double, Double, Int)] = [
            ("Slant · Week 6", .wr, 10, -0.85, 21.4, 0),
            ("Out route", .wr, 12, -1.45, 20.2, 1),
            ("Post · Week 5", .wr, 15, -0.6, 21.0, 3),
            ("Corner fade", .db, 8, -0.5, 19.6, 5),
            ("Flat release", .rb, 5, -1.3, 18.4, 8),
        ]
        let yards = 40.0
        let aspect = 9.0 / 16.0
        for (i, spec) in specs.enumerated() {
            let samples = TelemetryEngine.syntheticRoute(depth: spec.2, breakAngle: spec.3, topSpeed: spec.4, yardsAcross: yards, aspect: aspect, seed: Double(i))
            let geometry = TelemetryEngine.Geometry(yardsAcross: yards, aspect: aspect, downfieldSign: 1)
            let (metrics, insights) = TelemetryEngine.analyze(samples: samples, geometry: geometry, position: spec.1)
            let date = Calendar.current.date(byAdding: .day, value: -spec.5, to: .now) ?? .now
            plays.append(Play(
                title: spec.0, position: spec.1, date: date, source: .sample, videoFileName: nil,
                duration: samples.last?.t ?? 6.8, frameWidth: 1920, frameHeight: 1080,
                yardsAcross: yards, downfieldSign: 1, samples: samples, metrics: metrics, insights: insights,
                updatedAt: date, needsUpload: false
            ))
        }
        let throwSpecs: [(Double, Double, Double, ThrowResult)] = [
            (54, 1.9, 38, .complete), (49, 0.9, 12, .complete), (52, 2.1, 41, .incomplete),
            (47, 1.1, 18, .complete), (51, 1.4, 24, .complete), (45, 0.8, 9, .incomplete),
        ]
        for (i, s) in throwSpecs.enumerated() {
            throwRecords.append(ThrowRecord(
                number: -(i + 1), date: Date().addingTimeInterval(Double(-i) * 86_400 * 0.7),
                velocityMph: s.0, airTime: s.1, distanceYds: s.2, arcHeightYds: s.2 * 0.18, result: s.3,
                needsUpload: false
            ))
        }
    }
}
