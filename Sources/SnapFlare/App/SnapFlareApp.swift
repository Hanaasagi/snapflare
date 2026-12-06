import SwiftUI

/// The app scene. Started by `SnapFlareLauncher`, which is why this type is public.
public struct SnapFlareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    public init() {}

    public var body: some Scene {
        MenuBarExtra {
            PopoverContent(
                permission: appDelegate.permission, recents: appDelegate.recents,
                shortcuts: appDelegate.shortcuts, dismisser: appDelegate.popover)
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
            SettingsView(
                permission: appDelegate.permission, shortcuts: appDelegate.shortcuts,
                general: appDelegate.general, about: .live,
                onClose: { SettingsLauncher.live.settingsClosed() })
        }
    }
}

/// The popover, with the shortcut its empty state names following the one the user chose for the
/// full-screen capture: this view observes the shortcuts, which the scene itself does not.
///
/// It also tells the drawer of the recent screenshots how to close the popover: SwiftUI gives that
/// to the content of the popover alone, as the `dismiss` action of its environment.
private struct PopoverContent: View {
    let permission: PermissionState
    let recents: RecentShotsState
    @ObservedObject var shortcuts: ShortcutSettings
    let dismisser: PopoverDismisser
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ContentView(
            permission: permission, recents: recents,
            captureShortcut: shortcuts.binding(for: .fullScreen).map {
                KeyNames.live.string(for: $0)
            }
        )
        .onAppear { dismisser.register { [dismiss] in dismiss() } }
    }
}
