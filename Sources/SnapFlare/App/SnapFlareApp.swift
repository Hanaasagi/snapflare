import SwiftUI

/// The app scene. Started by `SnapFlareLauncher`, which is why this type is public.
public struct SnapFlareApp: App {
    @StateObject private var permission = PermissionState()

    public init() {}

    public var body: some Scene {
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
