import SwiftUI

@main
struct SnapFlareApp: App {
    var body: some Scene {
        MenuBarExtra("SnapFlare", systemImage: "camera.viewfinder") {
            ContentView()
        }
        .menuBarExtraStyle(.window)

        Settings {
            ContentView()
        }
    }
}
