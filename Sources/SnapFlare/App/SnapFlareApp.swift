import SwiftUI

/// The app scene. Started by `SnapFlareLauncher`, which is why this type is public.
///
/// The app has no icon in the menu bar and none in the Dock (F-015). Its only scene is Settings,
/// which the user reaches by opening the app again (`AppDelegate.applicationShouldHandleReopen`).
public struct SnapFlareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    public init() {}

    public var body: some Scene {
        // PARKED (menu bar popover): the icon in the menu bar and its popover are taken out in
        // M11.1 (F-015, ADR-049). The drawer of the recent screenshots (F-013) takes the place of
        // the list, Settings has Quit and Clear, and the shortcuts do the rest. The scene and
        // `PopoverContent` below stay as comments until the later cleanup removes the popover
        // and what only it used.
        //
        // MenuBarExtra {
        //     PopoverContent(
        //         permission: appDelegate.permission, recents: appDelegate.recents,
        //         shortcuts: appDelegate.shortcuts, dismisser: appDelegate.popover)
        // } label: {
        //     Label {
        //         Text("app.name", bundle: .snapflare)
        //     } icon: {
        //         Image(systemName: "camera.viewfinder")
        //     }
        // }
        // .menuBarExtraStyle(.window)
        // // By default the popover window only ever grows: it keeps the tallest height the
        // // content has had, and a shorter content (the recent list was emptied) floats in the
        // // middle of it, away from the menu bar. `.contentSize` makes the window follow the
        // // content both ways.
        // .windowResizability(.contentSize)

        Settings {
            LanguageRoot {
                SettingsView(
                    permission: appDelegate.permission, shortcuts: appDelegate.shortcuts,
                    general: appDelegate.general, about: .live,
                    onClose: { SettingsLauncher.live.settingsClosed() })
            }
        }
    }
}

// PARKED (menu bar popover): the content of the popover, with the shortcut its empty state names
// following the one the user chose for the full-screen capture: this view observed the
// shortcuts, which the scene itself does not. It also told the drawer of the recent screenshots
// how to close the popover: SwiftUI gives that to the content of the popover alone, as the
// `dismiss` action of its environment.
//
// private struct PopoverContent: View {
//     let permission: PermissionState
//     let recents: RecentShotsState
//     @ObservedObject var shortcuts: ShortcutSettings
//     let dismisser: PopoverDismisser
//     @Environment(\.dismiss) private var dismiss
//
//     var body: some View {
//         ContentView(
//             permission: permission, recents: recents,
//             captureShortcut: shortcuts.binding(for: .fullScreen).map {
//                 KeyNames.live.string(for: $0)
//             }
//         )
//         .onAppear { dismisser.register { [dismiss] in dismiss() } }
//     }
// }
