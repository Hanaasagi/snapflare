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
        // By default the popover window only ever grows: it keeps the tallest height the content
        // has had, and a shorter content (the recent list was emptied) floats in the middle of it,
        // away from the menu bar. `.contentSize` makes the window follow the content both ways.
        .windowResizability(.contentSize)

        Settings {
            SettingsView(permission: appDelegate.permission)
        }
    }
}
