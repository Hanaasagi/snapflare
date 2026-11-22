import SwiftUI

/// When the permission block is in the popover: only when the app cannot capture yet. Once the
/// permission is granted the block is gone and leaves no space behind, so that a user who has
/// nothing to fix is not shown a status that needs no action. See F-007.
enum PermissionBlockVisibility {
    static func isShown(for status: ScreenRecordingStatus) -> Bool {
        status != .granted
    }
}

extension View {
    /// Reads the permission again whenever this view appears and whenever the app becomes active
    /// again, which is how a grant made in System Settings shows up.
    func refreshing(_ permission: PermissionState) -> some View {
        onAppear { permission.refresh() }
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            ) { _ in
                permission.refresh()
            }
    }
}

/// Menu bar popover content, from the top: the permission block, which is only there while the
/// permission is missing, the recent screenshots, a divider and one row with Settings and Quit.
/// See F-007 and F-009.
struct ContentView: View {
    /// The width of the popover.
    static let width: CGFloat = 360

    @ObservedObject var permission: PermissionState
    @ObservedObject var recents: RecentShotsState
    /// How the shortcut that takes a screenshot is written, for the empty state; nil when the user
    /// has removed it.
    let captureShortcut: String?
    /// Opens the Settings window and gives the keyboard back when it closes.
    var launcher: SettingsLauncher = .live

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if PermissionBlockVisibility.isShown(for: permission.status) {
                PermissionStatusView(state: permission)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                Divider()
            }
            RecentShotsView(state: recents, shortcut: captureShortcut)
                .padding(.horizontal, 6)
            Divider()
            HStack {
                Button {
                    launcher.open(dismissPopover: { dismiss() }, openSettings: { openSettings() })
                } label: {
                    Text("menu.settings", bundle: .snapflare)
                }
                .keyboardShortcut(",")
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Text("menu.quit", bundle: .snapflare)
                }
                .keyboardShortcut("q")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: Self.width)
        .refreshing(permission)
    }
}

#Preview("Granted, no screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: []), captureShortcut: "⌃⌥D")
}

#Preview("Granted, no screenshots, no shortcut set") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: []), captureShortcut: nil)
}

#Preview("Granted, 1 screenshot") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: PreviewRecents.items(1)), captureShortcut: "⌃⌥D")
}

#Preview("Granted, 5 screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: PreviewRecents.items(5)), captureShortcut: "⌃⌥D")
}

#Preview("Denied, no screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.denied)),
        recents: .preview(items: []), captureShortcut: "⌃⌥D")
}

#Preview("Denied, 1 screenshot") {
    ContentView(
        permission: PermissionState(permission: .fixed(.denied)),
        recents: .preview(items: PreviewRecents.items(1)), captureShortcut: "⌃⌥D")
}

#Preview("Denied, 5 screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.denied)),
        recents: .preview(items: PreviewRecents.items(5)), captureShortcut: "⌃⌥D")
}

#Preview("Denied, after a request: with the restart hint") {
    let permission = PermissionState(permission: .fixed(.denied))
    permission.requestAccess()
    return ContentView(
        permission: permission, recents: .preview(items: PreviewRecents.items(5)),
        captureShortcut: "⌃⌥D")
}

#Preview("5 screenshots, dark") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: PreviewRecents.items(5)), captureShortcut: "⌃⌥D"
    )
    .preferredColorScheme(.dark)
}

#Preview("Denied, 5 screenshots, dark") {
    ContentView(
        permission: PermissionState(permission: .fixed(.denied)),
        recents: .preview(items: PreviewRecents.items(5)), captureShortcut: "⌃⌥D"
    )
    .preferredColorScheme(.dark)
}

#Preview("Empty, dark") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: []), captureShortcut: "⌃⌥D"
    )
    .preferredColorScheme(.dark)
}

#Preview("Simplified Chinese, 5 screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: PreviewRecents.items(5)), captureShortcut: "⌃⌥D"
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Simplified Chinese, no shortcut set") {
    ContentView(
        permission: PermissionState(permission: .fixed(.granted)),
        recents: .preview(items: []), captureShortcut: nil
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Simplified Chinese, denied, no screenshots") {
    ContentView(
        permission: PermissionState(permission: .fixed(.denied)),
        recents: .preview(items: []), captureShortcut: "⌃⌥D"
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
