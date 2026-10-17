import SwiftUI

@main
struct GameFilmApp: App {
    @State private var store: PlayStore
    @State private var camera = CameraModel()
    @State private var sync: CloudSync
    private let auth = AuthManager.shared

    init() {
        let store = PlayStore()
        _store = State(initialValue: store)
        _sync = State(initialValue: CloudSync(store: store, auth: AuthManager.shared))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(camera)
                .environment(auth)
                .environment(sync)
                .preferredColorScheme(.light)
        }
    }
}

/// Gates the tabs behind sign-in and kicks off sync when a session appears.
struct RootView: View {
    @Environment(AuthManager.self) private var auth
    @Environment(CloudSync.self) private var sync
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if auth.isLoading {
                Theme.canvas.ignoresSafeArea()
                ProgressView().tint(Theme.accent)
            } else if auth.user != nil {
                ContentView()
                    .transition(.opacity)
            } else {
                SignInView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: auth.user == nil)
        .animation(.easeInOut(duration: 0.3), value: auth.isLoading)
        .onChange(of: auth.user) { _, user in
            if user != nil { sync.scheduleSync() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, auth.user != nil { sync.scheduleSync() }
        }
        .task {
            if auth.user != nil { sync.scheduleSync() }
        }
    }
}
