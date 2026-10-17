import Foundation
import Network
import Observation
import Supabase

enum SyncStatus: Equatable {
    case signedOut
    case offline
    case syncing
    case synced
    case failed(String)

    var label: String {
        switch self {
        case .signedOut: "Not signed in"
        case .offline: "Offline"
        case .syncing: "Syncing"
        case .synced: "Synced"
        case .failed: "Sync failed"
        }
    }
}

/// Offline-first sync between `PlayStore` and Supabase.
///
/// Every local save marks records `needsUpload`; this engine pushes them, uploads clip
/// files, then pulls anything newer from the cloud. Newest `updatedAt` wins.
@Observable
final class CloudSync {
    private(set) var status: SyncStatus = .signedOut
    private(set) var isOnline = true
    private(set) var lastSyncedAt: Date?
    /// Plays whose clip file is currently being uploaded or downloaded.
    private(set) var transferringPlayIDs: Set<UUID> = []

    private let store: PlayStore
    private let auth: AuthManager
    private let monitor = NWPathMonitor()
    private var syncTask: Task<Void, Never>?
    private var rerunRequested = false
    private var debounceTask: Task<Void, Never>?

    nonisolated private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    nonisolated private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    init(store: PlayStore, auth: AuthManager) {
        self.store = store
        self.auth = auth
        store.onChange = { [weak self] in self?.scheduleSync(after: 1.2) }
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                let wasOnline = self.isOnline
                self.isOnline = online
                if !online, self.auth.user != nil {
                    self.status = .offline
                } else if online, !wasOnline {
                    self.scheduleSync(after: 0.3)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "gamefilm.network"))
    }

    var currentUserID: String? { auth.user?.id }

    // MARK: Scheduling

    func scheduleSync(after seconds: Double = 0) {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            if seconds > 0 {
                try? await Task.sleep(for: .seconds(seconds))
            }
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    func syncNow() async {
        guard auth.user != nil else {
            status = .signedOut
            return
        }
        guard isOnline else {
            status = .offline
            return
        }
        if let running = syncTask {
            rerunRequested = true
            await running.value
            return
        }
        let task = Task { await performSync() }
        syncTask = task
        await task.value
        syncTask = nil
        if rerunRequested {
            rerunRequested = false
            await syncNow()
        }
    }

    /// Clears local data and the session.
    func signOut() async {
        debounceTask?.cancel()
        syncTask?.cancel()
        syncTask = nil
        await auth.signOut()
        store.resetLocalData()
        status = .signedOut
        lastSyncedAt = nil
    }

    // MARK: Sync pass

    private func performSync() async {
        guard let user = auth.user else { return }
        status = .syncing
        guard await auth.ensureFreshToken(), let userID = auth.user?.id, userID == user.id else {
            status = auth.user == nil ? .signedOut : .failed("Session expired")
            return
        }
        do {
            try await pushProfile(user: user)
            try await pushPlays(userID: userID)
            try await pushThrows(userID: userID)
            try await pushDeletes(userID: userID)
            try await pullProfile(userID: userID)
            try await pullPlays(userID: userID)
            try await pullThrows(userID: userID)
            let daily = try await syncDailyProgress(userID: userID)
            let now = Date()
            store.finishSync(at: now, dailyReps: daily)
            lastSyncedAt = now
            status = .synced
            await uploadPendingVideos(userID: userID)
        } catch is CancellationError {
            status = .synced
        } catch {
            print("CloudSync failed: \(error)")
            status = isOnline ? .failed(friendly(error)) : .offline
        }
    }

    private func friendly(_ error: Error) -> String {
        let text = error.localizedDescription
        if text.lowercased().contains("offline") || text.lowercased().contains("internet") { return "No connection" }
        return "Will retry"
    }

    // MARK: Profile

    nonisolated private struct ProfileUpsert: Encodable, Sendable {
        let id: String
        let email: String
        let name: String?
        let avatarUrl: String?
        let position: String
        let yardsAcross: Double
        let downfieldRight: Bool
        let calibrationConfirmed: Bool
        let updatedAt: Date

        enum CodingKeys: String, CodingKey {
            case id, email, name, position
            case avatarUrl = "avatar_url"
            case yardsAcross = "yards_across"
            case downfieldRight = "downfield_right"
            case calibrationConfirmed = "calibration_confirmed"
            case updatedAt = "updated_at"
        }
    }

    nonisolated private struct ProfileIdentity: Encodable, Sendable {
        let id: String
        let email: String
        let name: String?
        let avatarUrl: String?

        enum CodingKeys: String, CodingKey {
            case id, email, name
            case avatarUrl = "avatar_url"
        }
    }

    private func pushProfile(user: AuthManager.User) async throws {
        if store.profileNeedsUpload {
            let row = ProfileUpsert(
                id: user.id, email: user.email, name: user.name, avatarUrl: user.picture,
                position: store.preferredPosition.rawValue,
                yardsAcross: store.calibration.yardsAcross,
                downfieldRight: store.calibration.downfieldRight,
                calibrationConfirmed: store.calibration.isConfirmed,
                updatedAt: Date()
            )
            try await supabase.from("profiles").upsert(row).execute()
            store.markProfileUploaded()
        } else {
            // Keep identity fresh and guarantee the row exists before child rows reference it.
            let identity = ProfileIdentity(id: user.id, email: user.email, name: user.name, avatarUrl: user.picture)
            try await supabase.from("profiles").upsert(identity).execute()
        }
    }

    private func pullProfile(userID: String) async throws {
        let rows: [ProfileRow] = try await supabase.from("profiles").select().eq("id", value: userID).limit(1).execute().value
        guard let row = rows.first, !store.profileNeedsUpload else { return }
        let remote = row.calibration
        let position = row.position.flatMap(PlayerPosition.init(rawValue:))
        if remote != store.calibration || (position != nil && position != store.preferredPosition) {
            store.applyCloudCalibration(remote, position: position)
        }
    }

    // MARK: Plays

    private func pushPlays(userID: String) async throws {
        let pending = store.plays.filter { $0.isCloudEligible && $0.needsUpload }
        guard !pending.isEmpty else { return }
        let rows = pending.map { PlayRow(play: $0, userId: userID) }
        try await supabase.from("plays").upsert(rows).execute()
        store.markUploaded(playIDs: pending.map(\.id))
    }

    private func pullPlays(userID: String) async throws {
        var query = supabase.from("plays").select().eq("user_id", value: userID)
        if let since = store.lastSyncAt {
            query = query.gt("updated_at", value: Self.isoFormatter.string(from: since.addingTimeInterval(-5)))
        }
        let rows: [PlayRow] = try await query.order("updated_at").execute().value
        for row in rows {
            if let local = store.plays.first(where: { $0.id == row.id }) {
                // A newer unsynced local edit wins; it will be pushed on the next pass.
                if local.needsUpload && local.updatedAt > row.updatedAt { continue }
                if store.pendingPlayDeletes.contains(row.id) { continue }
            }
            if row.deleted {
                store.removeFromCloud(playID: row.id)
            } else {
                var play = row.play
                if let local = store.plays.first(where: { $0.id == row.id }), local.videoFileName != nil, local.videoUploaded == false, row.videoUploaded == false {
                    play.videoFileName = local.videoFileName
                }
                store.replaceFromCloud(play)
            }
        }
    }

    // MARK: Throws

    private func pushThrows(userID: String) async throws {
        let pending = store.throwRecords.filter { $0.isCloudEligible && $0.needsUpload }
        guard !pending.isEmpty else { return }
        let rows = pending.map { ThrowCloudRow(record: $0, userId: userID) }
        try await supabase.from("throws").upsert(rows).execute()
        store.markUploaded(throwIDs: pending.map(\.id))
    }

    private func pullThrows(userID: String) async throws {
        var query = supabase.from("throws").select().eq("user_id", value: userID)
        if let since = store.lastSyncAt {
            query = query.gt("updated_at", value: Self.isoFormatter.string(from: since.addingTimeInterval(-5)))
        }
        let rows: [ThrowCloudRow] = try await query.order("updated_at").execute().value
        for row in rows {
            if let local = store.throwRecords.first(where: { $0.id == row.id }) {
                if local.needsUpload && local.updatedAt > row.updatedAt { continue }
            }
            if store.pendingThrowDeletes.contains(row.id) { continue }
            if row.deleted {
                store.removeFromCloud(throwID: row.id)
            } else {
                store.replaceFromCloud(row.record)
            }
        }
    }

    // MARK: Deletes

    private func pushDeletes(userID: String) async throws {
        let playIDs = store.pendingPlayDeletes
        let throwIDs = store.pendingThrowDeletes
        guard !playIDs.isEmpty || !throwIDs.isEmpty else { return }
        if !playIDs.isEmpty {
            let rows = playIDs.map { PlayRow(tombstone: $0, userId: userID, title: "Deleted", position: .wr, date: Date()) }
            try await supabase.from("plays").upsert(rows).execute()
            let paths = playIDs.map { "\(userID)/\($0.uuidString).mp4" }
            _ = try? await supabase.storage.from("clips").remove(paths: paths)
        }
        if !throwIDs.isEmpty {
            let rows = throwIDs.map { ThrowCloudRow(tombstone: $0, userId: userID) }
            try await supabase.from("throws").upsert(rows).execute()
        }
        store.clearPendingDeletes(playIDs: playIDs, throwIDs: throwIDs)
    }

    // MARK: Daily progress

    private func syncDailyProgress(userID: String) async throws -> [String: Int] {
        let cal = Calendar.current
        var touched = Set<Date>()
        for play in store.plays where play.isCloudEligible { touched.insert(cal.startOfDay(for: play.date)) }
        for record in store.throwRecords where record.isCloudEligible { touched.insert(cal.startOfDay(for: record.date)) }
        let recent = touched.filter { cal.dateComponents([.day], from: $0, to: .now).day ?? 0 <= 45 }
        let rows = recent.map { day in
            DailyProgressRow(userId: userID, day: Self.dayFormatter.string(from: day), reps: store.localReps(on: day), updatedAt: Date())
        }
        if !rows.isEmpty {
            try await supabase.from("daily_progress").upsert(rows).execute()
        }
        let remote: [DailyProgressRow] = try await supabase.from("daily_progress").select().eq("user_id", value: userID).execute().value
        var result: [String: Int] = [:]
        for row in remote { result[row.day] = row.reps }
        return result
    }

    // MARK: Clips

    private func clipPath(userID: String, play: Play) -> String {
        "\(userID)/\(play.id.uuidString).mp4"
    }

    private func uploadPendingVideos(userID: String) async {
        let pending = store.plays.filter {
            $0.isCloudEligible && $0.videoFileName != nil && !$0.videoUploaded && !transferringPlayIDs.contains($0.id)
        }
        for play in pending {
            guard isOnline, auth.user?.id == userID, let url = store.videoURL(for: play) else { continue }
            transferringPlayIDs.insert(play.id)
            defer { transferringPlayIDs.remove(play.id) }
            do {
                let data = try Data(contentsOf: url)
                try await supabase.storage.from("clips").upload(
                    clipPath(userID: userID, play: play),
                    data: data,
                    options: FileOptions(contentType: "video/mp4", upsert: true)
                )
                store.markUploaded(playIDs: [], videoUploadedIDs: [play.id])
                if var updated = store.plays.first(where: { $0.id == play.id }) {
                    updated.updatedAt = Date()
                    try await supabase.from("plays").upsert(PlayRow(play: updated, userId: userID)).execute()
                }
            } catch {
                print("Clip upload failed for \(play.id): \(error)")
            }
        }
    }

    /// Returns a local file URL for the play's clip, downloading it from the cloud if needed.
    func ensureLocalVideo(for play: Play) async -> URL? {
        if let url = store.videoURL(for: play) { return url }
        guard play.videoUploaded, let userID = currentUserID, isOnline else { return nil }
        transferringPlayIDs.insert(play.id)
        defer { transferringPlayIDs.remove(play.id) }
        do {
            let data = try await supabase.storage.from("clips").download(path: clipPath(userID: userID, play: play))
            let name = play.videoFileName ?? "\(play.id.uuidString).mp4"
            let dest = PlayStore.clipsURL.appendingPathComponent(name)
            try data.write(to: dest, options: .atomic)
            if var updated = store.plays.first(where: { $0.id == play.id }) {
                updated.videoFileName = name
                store.replaceFromCloud(updated)
            }
            return dest
        } catch {
            print("Clip download failed for \(play.id): \(error)")
            return nil
        }
    }

    /// Describes where a play's clip lives, for small UI badges.
    func clipState(for play: Play) -> ClipState {
        guard play.isCloudEligible, play.videoFileName != nil || play.videoUploaded else { return .none }
        if transferringPlayIDs.contains(play.id) { return .transferring }
        let local = store.videoURL(for: play) != nil
        if local && play.videoUploaded { return .synced }
        if local { return .pendingUpload }
        return .cloudOnly
    }

    enum ClipState {
        case none
        case pendingUpload
        case transferring
        case synced
        case cloudOnly
    }
}
