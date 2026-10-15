import SwiftUI

@main
struct GameFilmApp: App {
    @State private var store = PlayStore()
    @State private var camera = CameraModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(camera)
                .preferredColorScheme(.light)
        }
    }
}
