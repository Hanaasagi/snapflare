import SwiftUI

@main
struct SnapFlareApp: App {
    @StateObject private var permission = PermissionState()

    var body: some Scene {
        MenuBarExtra {
            ContentView(permission: permission)
        } label: {
            Label {
                Text("app.name", bundle: .snapflare)
            } icon: {
                Image(systemName: "camera.viewfinder")
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            ContentView(permission: permission)
        }
    }
}
