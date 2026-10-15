import SwiftUI

struct CalibrationSheet: View {
    @Environment(PlayStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var yards: Double = 25
    @State private var downfieldRight: Bool = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("How much field fits across the frame?")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text("Count the yard lines left to right in your camera view. Every big line is 5 yards. This turns pixels into real yards and MPH.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Int(yards))")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("yards across")
                                .font(.headline)
                                .foregroundStyle(Theme.secondary)
                        }
                        Slider(value: $yards, in: 10...60, step: 1)
                            .tint(Theme.accent)
                        CalibrationDiagram(yards: yards, downfieldRight: downfieldRight)
                            .frame(height: 110)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Which way is downfield?")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        PillSegmented(
                            options: Direction.allCases,
                            selection: Binding(
                                get: { downfieldRight ? .right : .left },
                                set: { downfieldRight = $0 == .right }
                            ),
                            title: { $0.rawValue }
                        )
                    }
                    .card()

                    Button("Save calibration") {
                        store.calibration = FieldCalibration(yardsAcross: yards, downfieldRight: downfieldRight, isConfirmed: true)
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .sensoryFeedback(.success, trigger: store.calibration)
                }
                .padding(16)
            }
            .background(Theme.canvas)
            .navigationTitle("Field calibration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear {
            yards = store.calibration.yardsAcross
            downfieldRight = store.calibration.downfieldRight
        }
        .presentationDetents([.large])
    }

    enum Direction: String, CaseIterable, Identifiable {
        case left = "← Left"
        case right = "Right →"
        var id: String { rawValue }
    }
}

private struct CalibrationDiagram: View {
    let yards: Double
    let downfieldRight: Bool

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: rect, cornerRadius: 16), with: .color(Theme.field))
            let lines = Int(yards / 5)
            for i in 0...max(lines, 1) {
                let x = size.width * CGFloat(i) / CGFloat(max(lines, 1))
                var p = Path()
                p.move(to: CGPoint(x: x, y: 10))
                p.addLine(to: CGPoint(x: x, y: size.height - 10))
                context.stroke(p, with: .color(.white), lineWidth: 2)
            }
            var arrow = Path()
            let y = size.height / 2
            let start = downfieldRight ? size.width * 0.2 : size.width * 0.8
            let end = downfieldRight ? size.width * 0.8 : size.width * 0.2
            arrow.move(to: CGPoint(x: start, y: y))
            arrow.addLine(to: CGPoint(x: end, y: y))
            let dir: CGFloat = downfieldRight ? -1 : 1
            arrow.move(to: CGPoint(x: end + dir * 12, y: y - 9))
            arrow.addLine(to: CGPoint(x: end, y: y))
            arrow.addLine(to: CGPoint(x: end + dir * 12, y: y + 9))
            context.stroke(arrow, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
        .animation(.easeInOut, value: yards)
    }
}
