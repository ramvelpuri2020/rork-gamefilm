import SwiftUI

enum OverlayMode: String, CaseIterable, Identifiable {
    case speed = "Speed"
    case route = "Route"
    case breakCut = "Break"

    var id: String { rawValue }
}

/// Broadcast-style graphics locked to the tracked player: dotted route trail, speed tag, depth label and break marker.
struct TelemetryOverlay: View {
    let trail: [TelemetrySample]
    let current: TelemetrySample?
    let speedMph: Double
    let depthYds: Double
    var breakPoint: CGPoint?
    var breakDuration: Double?
    var showsSpeed: Bool = true
    var showsRoute: Bool = true
    var showsBreak: Bool = true
    var playerHeight: CGFloat = 0.18
    let contentSize: CGSize
    var fill: Bool = true

    var body: some View {
        GeometryReader { proxy in
            let mapper = FrameMapper(contentSize: contentSize, viewSize: proxy.size, fill: fill)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    guard showsRoute || showsBreak, trail.count > 1 else { return }
                    let stride = max(1, trail.count / 40)
                    var index = 0
                    while index < trail.count {
                        let s = trail[index]
                        let p = mapper.point(s.x, s.y)
                        let progress = Double(index) / Double(max(trail.count - 1, 1))
                        let r: CGFloat = 2.5 + CGFloat(progress) * 2.5
                        context.fill(
                            Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                            with: .color(Theme.accent.opacity(0.35 + progress * 0.65))
                        )
                        index += stride
                    }
                }
                .allowsHitTesting(false)

                if let current {
                    let p = mapper.point(current.x, current.y)
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .shadow(color: .black.opacity(0.25), radius: 4)
                        .position(p)

                    if showsSpeed {
                        let headY = p.y - playerHeight * mapper.displayRect.height
                        SpeedTag(speed: speedMph)
                            .position(x: p.x, y: max(headY - 24, 30))
                    }

                    if showsRoute && depthYds > 0.5 {
                        Text(String(format: "Depth %.1f yds", depthYds))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.92), in: .capsule)
                            .position(x: p.x, y: p.y + 30)
                    }
                }

                if showsBreak, let breakPoint {
                    let p = mapper.point(breakPoint.x, breakPoint.y)
                    ZStack {
                        Circle().stroke(Theme.accent, lineWidth: 2).frame(width: 26, height: 26)
                        Circle().fill(.white).frame(width: 9, height: 9)
                    }
                    .position(p)
                    if let breakDuration {
                        Text(String(format: "Break %.2fs", breakDuration))
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.ink.opacity(0.85), in: .capsule)
                            .position(x: p.x, y: p.y - 26)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct SpeedTag: View {
    let speed: Double

    var body: some View {
        VStack(spacing: 0) {
            Text(String(format: "%.1f MPH", speed))
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.accent, in: .capsule)
                .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1))
            Rectangle().fill(Theme.accent).frame(width: 2, height: 8)
        }
        .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
    }
}

/// Flat vector stand-in for sample plays that have no recorded video.
struct FieldBackdrop: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.field))
            let count = 8
            for i in 0...count {
                let x = size.width * CGFloat(i) / CGFloat(count)
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(.white.opacity(i % 2 == 0 ? 0.95 : 0.55)), lineWidth: i % 2 == 0 ? 2 : 1)
                for row in [0.33, 0.66] {
                    var hash = Path()
                    let mid = x + size.width / CGFloat(count) / 2
                    hash.move(to: CGPoint(x: mid, y: size.height * row - 4))
                    hash.addLine(to: CGPoint(x: mid, y: size.height * row + 4))
                    if i < count { context.stroke(hash, with: .color(.white.opacity(0.7)), lineWidth: 1.5) }
                }
            }
            let labels = ["10", "20", "30", "40"]
            for (i, label) in labels.enumerated() {
                let x = size.width * CGFloat(i * 2 + 2) / CGFloat(count)
                context.draw(
                    Text(label).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white),
                    at: CGPoint(x: x, y: size.height - 16)
                )
            }
        }
    }
}
