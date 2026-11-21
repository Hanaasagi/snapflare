import SwiftUI

/// The app scene. Started by `SnapFlareLauncher`, which is why this type is public.
public struct SnapFlareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    public init() {}

    public var body: some Scene {
        MenuBarExtra {
            ContentView(
                permission: appDelegate.permission, recents: appDelegate.recents,
                captureShortcut: appDelegate.captureBinding.displayString)
        } label: {
            Label {
                Text("app.name", bundle: .snapflare)
            } icon: {
                Image(systemName: "camera.viewfinder")
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(permission: appDelegate.permission)
        }
    }
}
