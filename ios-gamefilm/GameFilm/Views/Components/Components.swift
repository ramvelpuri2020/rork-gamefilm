import SwiftUI

/// Capsule segmented control with a black selected pill, as in the design reference.
struct PillSegmented<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let selected = option == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .white : Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if selected {
                                Capsule().fill(Theme.ink).matchedGeometryEffect(id: "pill", in: namespace)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.chip, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct ScoreRing: View {
    let score: Int
    var size: CGFloat = 96
    var lineWidth: CGFloat = 10
    var color: Color = Theme.accent
    var showsCaption: Bool = false
    @State private var animated: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(Theme.chip, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: animated)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)")
                    .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if showsCaption {
                    Text("of 100").font(.caption2).foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(0.1)) {
                animated = Double(score) / 100
            }
        }
        .onChange(of: score) { _, newValue in
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { animated = Double(newValue) / 100 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Score \(score) of 100")
    }
}

struct MetricTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 3)
        .accessibilityElement(children: .combine)
    }
}

struct StatusDot: View {
    let isOn: Bool
    let onText: String
    let offText: String

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(isOn ? Theme.success : Theme.accent)
                .frame(width: 10, height: 10)
                .overlay {
                    if !isOn {
                        Circle().stroke(Theme.accent.opacity(0.4), lineWidth: 4).scaleEffect(1.6)
                    }
                }
            Text(isOn ? onText : offText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.ink)
        }
        .animation(.easeInOut, value: isOn)
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(title).font(.headline).foregroundStyle(Theme.ink)
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(Theme.secondary).monospacedDigit()
            }
        }
    }
}

struct GlassPill<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(.white.opacity(0.94), in: .capsule)
            .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
    }
}

struct EmptyCard: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 52, height: 52)
                .background(Theme.accentSoft, in: .circle)
            Text(title).font(.headline).foregroundStyle(Theme.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
    }
}

extension Double {
    var timecode: String {
        let total = max(self, 0)
        let minutes = Int(total) / 60
        let seconds = Int(total) % 60
        let millis = Int((total - floor(total)) * 1000)
        return String(format: "%02d:%02d.%03d", minutes, seconds, millis)
    }
}
