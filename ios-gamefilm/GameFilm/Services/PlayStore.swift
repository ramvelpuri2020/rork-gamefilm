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
        didSet { save() }
    }
    var selectedPlayID: UUID?
    var selectedTab: AppTab = .upload

    private struct Snapshot: Codable {
        var plays: [Play]
        var throwRecords: [ThrowRecord]
        var calibration: FieldCalibration
    }

    private var isLoading = false

    init() {
        load()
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
        plays.append(play)
        save()
    }

    func open(_ play: Play) {
        selectedPlayID = play.id
        selectedTab = .analysis
    }

    func delete(_ play: Play) {
        if let url = videoURL(for: play) { try? FileManager.default.removeItem(at: url) }
        plays.removeAll { $0.id == play.id }
        if selectedPlayID == play.id { selectedPlayID = nil }
        save()
    }

    func rename(_ play: Play, to title: String) {
        guard let i = plays.firstIndex(where: { $0.id == play.id }) else { return }
        plays[i].title = title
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
        throwRecords.append(record)
        save()
    }

    func setResult(_ result: ThrowResult, for record: ThrowRecord) {
        guard let i = throwRecords.firstIndex(where: { $0.id == record.id }) else { return }
        throwRecords[i].result = result
        save()
    }

    func deleteThrow(_ record: ThrowRecord) {
        throwRecords.removeAll { $0.id == record.id }
        save()
    }

    // MARK: Persistence

    private func save() {
        guard !isLoading else { return }
        let snapshot = Snapshot(plays: plays, throwRecords: throwRecords, calibration: calibration)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: storeURL, options: .atomic)
        } catch {
            print("GameFilm save failed: \(error.localizedDescription)")
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        if let data = try? Data(contentsOf: storeURL),
           let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
            plays = snapshot.plays
            throwRecords = snapshot.throwRecords
            calibration = snapshot.calibration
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
                yardsAcross: yards, downfieldSign: 1, samples: samples, metrics: metrics, insights: insights
            ))
        }
        let throwSpecs: [(Double, Double, Double, ThrowResult)] = [
            (54, 1.9, 38, .complete), (49, 0.9, 12, .complete), (52, 2.1, 41, .incomplete),
            (47, 1.1, 18, .complete), (51, 1.4, 24, .complete), (45, 0.8, 9, .incomplete),
        ]
        for (i, s) in throwSpecs.enumerated() {
            throwRecords.append(ThrowRecord(
                number: -(i + 1), date: Date().addingTimeInterval(Double(-i) * 86_400 * 0.7),
                velocityMph: s.0, airTime: s.1, distanceYds: s.2, arcHeightYds: s.2 * 0.18, result: s.3
            ))
        }
    }
}
