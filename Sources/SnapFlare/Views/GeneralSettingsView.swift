import AppKit
import SwiftUI

/// The General page of the Settings window (F-009, M11.10 v2): one card with two preferences
/// (edit in place, menu-bar icon), then a "Permission" group with the Screen Recording row. The
/// language picker lives in the window toolbar (`LanguageToolbarPicker`), reachable from every
/// page. The old standalone Permission page moved here; the permission entry lands on this page.
struct GeneralPage: View {
    @ObservedObject var settings: GeneralSettings
    @ObservedObject var permission: PermissionState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsCard {
                QuickEditSettingsView(settings: settings.quickEdit)
                SettingsRowDivider()
                MenuBarSettingsView(settings: settings.menuBar)
            }
            SettingsGroup(title: "settings.general.group.permission") {
                PermissionCard(state: permission)
            }
        }
        .onAppear { refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)
        ) { _ in refresh() }
    }

    private func refresh() {
        settings.refresh()
        permission.refresh()
    }
}

extension GeneralSettings {
    /// A page for previews: no real folder or preference is read or written.
    static func preview(
        custom: String? = nil, exists: Bool = true, recents: RecentsSettings = .preview(),
        quickEdit: QuickEditSettings = .preview(), menuBar: MenuBarSettings = .preview(),
        language: LanguageStore = .preview(), copyToClipboard: Bool = true,
        quit: @escaping @MainActor () -> Void = {}
    ) -> GeneralSettings {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let state = PreviewFolder(custom: custom)
        return GeneralSettings(
            location: ScreenshotLocation(
                preference: { nil },
                desktop: { home.appendingPathComponent("Desktop", isDirectory: true) },
                isFolder: { _ in exists }, custom: { state.custom }),
            setFolder: { state.custom = $0 },
            pickFolder: { nil }, reveal: { _ in }, recents: recents,
            quickEdit: quickEdit, menuBar: menuBar, language: language,
            copyToClipboard: copyToClipboard, quit: quit)
    }

    /// The folder a preview page has chosen, which a button of the page can change.
    private final class PreviewFolder: @unchecked Sendable {
        var custom: String?
        init(custom: String?) { self.custom = custom }
    }
}

#Preview("General: granted") {
    GeneralPage(settings: .preview(), permission: PermissionState(permission: .fixed(.granted)))
        .padding(22).frame(width: 500)
}
#Preview("General: quick edit on, menu bar off, denied") {
    GeneralPage(
        settings: .preview(quickEdit: .preview(isOn: true), menuBar: .preview(isOn: false)),
        permission: PermissionState(permission: .fixed(.denied))
    ).padding(22).frame(width: 500)
}
#Preview("General: dark") {
    GeneralPage(
        settings: .preview(quickEdit: .preview(isOn: true)),
        permission: PermissionState(permission: .fixed(.granted))
    )
    .padding(22).frame(width: 500).preferredColorScheme(.dark)
}
#Preview("General: Simplified Chinese") {
    GeneralPage(
        settings: .preview(menuBar: .preview(isOn: false)),
        permission: PermissionState(permission: .fixed(.denied))
    )
    .padding(22).frame(width: 500).environment(\.locale, Locale(identifier: "zh-Hans"))
}
