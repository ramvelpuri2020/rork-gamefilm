import SwiftUI

struct ContentView: View {
    @Environment(PlayStore.self) private var store
    @Environment(CameraModel.self) private var camera
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.selectedTab) {
            Tab("Upload", systemImage: "square.and.arrow.up", value: AppTab.upload) {
                UploadView()
            }
            Tab("Telemetry", systemImage: "dot.radiowaves.left.and.right", value: AppTab.telemetry) {
                TelemetryView()
            }
            Tab("Live QB", systemImage: "football", value: AppTab.liveQB) {
                LiveQBView()
            }
            Tab("Analysis", systemImage: "chart.bar.xaxis", value: AppTab.analysis) {
                AnalysisView()
            }
            Tab("Progress", systemImage: "trophy", value: AppTab.progress) {
                ProgressTabView()
            }
        }
        .tint(Theme.accent)
        .onAppear { syncCamera() }
        .onChange(of: store.selectedTab) { _, _ in syncCamera() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { syncCamera() } else if phase == .background { camera.stop() }
        }
    }

    private func syncCamera() {
        switch store.selectedTab {
        case .telemetry:
            camera.start(mode: .player, calibration: store.calibration)
        case .liveQB:
            camera.start(mode: .throwArc, calibration: store.calibration)
        default:
            if camera.status == .running { camera.stop() }
        }
    }
}
