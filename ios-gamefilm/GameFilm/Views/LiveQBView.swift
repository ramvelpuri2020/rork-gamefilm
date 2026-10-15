import SwiftUI
import UIKit

struct LiveQBView: View {
    @Environment(PlayStore.self) private var store
    @Environment(CameraModel.self) private var camera
    @State private var isSessionLive = false
    @State private var range: ThrowRange = .today
    @State private var showCalibration = false
    @State private var lastArc: [CGPoint] = []
    @State private var throwTrigger = 0

    enum ThrowRange: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "7 days"
        case season = "Season"
        var id: String { rawValue }
    }

    private var filtered: [ThrowRecord] {
        let all = store.sortedThrows
        switch range {
        case .today: return all.filter { Calendar.current.isDateInToday($0.date) }
        case .week: return all.filter { $0.date > Date().addingTimeInterval(-7 * 86_400) }
        case .season: return all
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    cameraCard
                        .frame(height: proxy.size.height * 0.46 + proxy.safeAreaInsets.top)
                    VStack(spacing: 14) {
                        PillSegmented(options: ThrowRange.allCases, selection: $range, title: { $0.rawValue })
                        statRow
                        throwChart
                        recentThrows
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollIndicators(.hidden)
        }
        .background(Theme.canvas)
        .sheet(isPresented: $showCalibration) { CalibrationSheet() }
        .onChange(of: store.calibration) { _, newValue in camera.updateCalibration(newValue) }
        .onChange(of: camera.throwCounter) { _, _ in recordDetectedThrow() }
        .sensoryFeedback(.success, trigger: throwTrigger)
    }

    // MARK: Camera

    private var cameraCard: some View {
        ZStack {
            switch camera.status {
            case .running:
                CameraPreview(session: camera.engine.session, rotation: camera.rotation)
                ArcOverlay(points: camera.arcPoints.isEmpty ? lastArc : camera.arcPoints, contentSize: camera.frameSize, isFading: camera.arcPoints.isEmpty)
            case .unauthorized:
                CameraMessage(symbol: "video.slash.fill", title: "Camera access is off", message: "Allow camera access to track throws live.", actionTitle: "Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            case .noDevice:
                CameraMessage(symbol: "camera.fill", title: "No camera found", message: "Throw tracking needs a camera.", actionTitle: nil, action: nil)
            case let .failed(message):
                CameraMessage(symbol: "exclamationmark.triangle.fill", title: "Camera unavailable", message: message, actionTitle: nil, action: nil)
            case .idle:
                Color.black
            }
        }
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30))
        .overlay(alignment: .top) {
            HStack {
                GlassPill {
                    HStack(spacing: 8) {
                        Circle().fill(isSessionLive ? Theme.miss : Theme.secondary).frame(width: 12, height: 12)
                            .phaseAnimator([1.0, 0.4]) { view, value in
                                view.opacity(isSessionLive ? value : 1)
                            } animation: { _ in .easeInOut(duration: 0.7) }
                        Text(isSessionLive ? "LIVE" : "Paused")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.ink)
                    }
                }
                Spacer()
                if let last = store.sortedThrows.first(where: { $0.number > 0 }) {
                    GlassPill {
                        Text("\(last.depthLabel) · \(Int(last.distanceYds.rounded())) yds")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 60)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.35)) { isSessionLive.toggle() }
                } label: {
                    Label(isSessionLive ? "End session" : "Start session", systemImage: isSessionLive ? "stop.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 46)
                        .background(isSessionLive ? Theme.ink : Theme.accent, in: .capsule)
                }
                .buttonStyle(PressableStyle())
                .disabled(camera.status != .running)

                Button { showCalibration = true } label: {
                    Image(systemName: "ruler")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 46, height: 46)
                        .background(.white.opacity(0.94), in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Field calibration")
            }
            .padding(.bottom, 16)
        }
    }

    private func recordDetectedThrow() {
        guard isSessionLive, let detected = camera.lastDetectedThrow else { return }
        lastArc = detected.points
        let record = ThrowRecord(
            number: store.nextThrowNumber,
            date: .now,
            velocityMph: detected.velocityMph,
            airTime: detected.airTime,
            distanceYds: detected.distanceYds,
            arcHeightYds: detected.arcHeightYds,
            result: .pending
        )
        withAnimation(.spring(response: 0.4)) { store.addThrow(record) }
        throwTrigger += 1
    }

    // MARK: Stats

    private var statRow: some View {
        let latest = filtered.first
        let avgVelocity = filtered.isEmpty ? 0 : filtered.map(\.velocityMph).reduce(0, +) / Double(filtered.count)
        return HStack(spacing: 10) {
            MetricTile(value: latest.map { String(format: "%.0f mph", $0.velocityMph) } ?? "–", label: "Velocity")
            MetricTile(value: latest.map { String(format: "%.2f s", $0.airTime) } ?? "–", label: "Air time")
            MetricTile(value: filtered.isEmpty ? "–" : String(format: "%.0f mph", avgVelocity), label: "Avg velo")
        }
    }

    private var throwChart: some View {
        let completes = filtered.filter { $0.result == .complete }.count
        let graded = filtered.filter { $0.result != .pending }.count
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Throw chart", trailing: "\(completes)/\(graded) completions")
            ThrowChartField(throwRecords: filtered)
                .frame(height: 130)
                .clipShape(.rect(cornerRadius: 14))
            HStack(spacing: 16) {
                legend(color: Theme.accent, filled: true, text: "Complete")
                legend(color: Theme.secondary, filled: false, text: "Incomplete")
                legend(color: Theme.ink, filled: true, text: "Ungraded")
            }
            .frame(maxWidth: .infinity)
        }
        .card()
    }

    private func legend(color: Color, filled: Bool, text: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(filled ? color : .clear)
                .overlay(Circle().stroke(color, lineWidth: 1.5))
                .frame(width: 10, height: 10)
            Text(text).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private var recentThrows: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: "Recent throws", trailing: filtered.isEmpty ? nil : "\(filtered.count)")
                .padding(.bottom, 6)
            if filtered.isEmpty {
                Text(isSessionLive ? "Throw the ball through the frame — arcs are detected automatically." : "Start a session and point the camera at the throw from the side.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 8)
            }
            ForEach(Array(filtered.prefix(12))) { record in
                ThrowRow(record: record)
                if record.id != filtered.prefix(12).last?.id {
                    Divider().overlay(Theme.hairline)
                }
            }
        }
        .card()
    }
}

private struct ThrowRow: View {
    @Environment(PlayStore.self) private var store
    let record: ThrowRecord

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.number > 0 ? "#\(record.number)  \(record.depthLabel) · \(Int(record.distanceYds.rounded())) yds" : "Sample  \(record.depthLabel) · \(Int(record.distanceYds.rounded())) yds")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text(String(format: "%.0f mph · %.2fs air", record.velocityMph, record.airTime))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
            }
            Spacer()
            Menu {
                Button("Complete", systemImage: "checkmark.circle") { store.setResult(.complete, for: record) }
                Button("Incomplete", systemImage: "xmark.circle") { store.setResult(.incomplete, for: record) }
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) {
                    withAnimation { store.deleteThrow(record) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(label).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .foregroundStyle(labelColor)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(labelColor.opacity(0.1), in: .capsule)
            }
        }
        .padding(.vertical, 8)
    }

    private var color: Color {
        switch record.result {
        case .complete: Theme.success
        case .incomplete: Theme.miss
        case .pending: Theme.secondary
        }
    }

    private var label: String {
        switch record.result {
        case .complete: "Complete"
        case .incomplete: "Incomplete"
        case .pending: "Grade"
        }
    }

    private var labelColor: Color {
        switch record.result {
        case .complete: Theme.success
        case .incomplete: Theme.miss
        case .pending: Theme.accent
        }
    }
}

struct ArcOverlay: View {
    let points: [CGPoint]
    let contentSize: CGSize
    var isFading: Bool = false

    var body: some View {
        GeometryReader { proxy in
            let mapper = FrameMapper(contentSize: contentSize, viewSize: proxy.size, fill: true)
            Canvas { context, _ in
                guard points.count > 1 else { return }
                for (i, point) in points.enumerated() {
                    let p = mapper.point(Double(point.x), Double(point.y))
                    let r: CGFloat = 3.5
                    context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                                 with: .color(Theme.accent.opacity(0.4 + 0.6 * Double(i) / Double(points.count))))
                }
                if let last = points.last {
                    let p = mapper.point(Double(last.x), Double(last.y))
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)), with: .color(Theme.accent))
                    context.stroke(Path(ellipseIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)), with: .color(.white), lineWidth: 3)
                }
            }
            .opacity(isFading ? 0.6 : 1)
        }
        .allowsHitTesting(false)
    }
}

private struct ThrowChartField: View {
    let throwRecords: [ThrowRecord]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.field))
            let maxYards = 60.0
            for i in 0...6 {
                let x = size.width * CGFloat(i) / 6
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(.white.opacity(i == 0 ? 1 : 0.8)), lineWidth: i == 0 ? 3 : 1.5)
                if i > 0 {
                    context.draw(Text("\(i * 10)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white),
                                 at: CGPoint(x: x - 12, y: size.height - 12))
                }
            }
            for record in throwRecords.prefix(60) {
                let x = size.width * CGFloat(min(record.distanceYds, maxYards) / maxYards)
                let jitter = CGFloat(record.id.uuid.0) / 255
                let y = 14 + (size.height - 40) * jitter
                let rect = CGRect(x: x - 6, y: y - 6, width: 12, height: 12)
                switch record.result {
                case .complete:
                    context.fill(Path(ellipseIn: rect), with: .color(Theme.accent))
                    context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1.5)
                case .incomplete:
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                    context.stroke(Path(ellipseIn: rect), with: .color(Theme.secondary), lineWidth: 1.5)
                case .pending:
                    context.fill(Path(ellipseIn: rect), with: .color(Theme.ink))
                }
            }
        }
        .accessibilityLabel("Throw depth chart with \(throwRecords.count) throws")
    }
}
