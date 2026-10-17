import SwiftUI

/// Small "Synced / Syncing / Offline" indicator used in headers.
struct SyncStatusPill: View {
    @Environment(CloudSync.self) private var sync

    var body: some View {
        HStack(spacing: 6) {
            Group {
                switch sync.status {
                case .syncing:
                    ProgressView().controlSize(.mini).tint(Theme.accent)
                case .synced:
                    Image(systemName: "checkmark.icloud.fill").foregroundStyle(Theme.success)
                case .offline:
                    Image(systemName: "icloud.slash").foregroundStyle(Theme.secondary)
                case .failed:
                    Image(systemName: "exclamationmark.icloud").foregroundStyle(Theme.accent)
                case .signedOut:
                    Image(systemName: "icloud").foregroundStyle(Theme.secondary)
                }
            }
            .font(.caption.weight(.semibold))
            .frame(width: 14, height: 14)
            Text(sync.status.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.chip, in: .capsule)
        .animation(.easeInOut(duration: 0.2), value: sync.status)
        .accessibilityLabel("Cloud sync: \(sync.status.label)")
    }
}

/// Clip location badge shown on play rows and the replay card.
struct ClipStateBadge: View {
    @Environment(CloudSync.self) private var sync
    let play: Play

    var body: some View {
        switch sync.clipState(for: play) {
        case .none, .synced:
            EmptyView()
        case .pendingUpload:
            badge("arrow.up.circle", "Upload pending", Theme.secondary)
        case .transferring:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini).tint(Theme.accent)
                Text("Uploading").font(.caption2.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        case .cloudOnly:
            badge("icloud.and.arrow.down", "In cloud", Theme.accent)
        }
    }

    private func badge(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.caption2.weight(.bold))
            Text(text).font(.caption2.weight(.semibold))
        }
        .foregroundStyle(color)
    }
}
