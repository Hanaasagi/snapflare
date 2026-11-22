import SwiftUI

/// The tabs of the Settings window, in the order they are shown (F-009).
enum SettingsTab: CaseIterable, Hashable {
    case general
    case shortcuts
    case permission
    case about

    /// The key of the name of the tab in the String Catalog.
    var titleKey: String {
        switch self {
        case .general: "settings.tab.general"
        case .shortcuts: "settings.tab.shortcuts"
        case .permission: "settings.tab.permission"
        case .about: "settings.tab.about"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .permission: "lock.shield"
        case .about: "info.circle"
        }
    }
}

/// The content of the Settings window: four tabs (F-009).
///
/// The window is as wide as `width` and as tall as the tab that is shown, in both directions: every
/// page asks for its own height, and the framework sizes the window to it.
struct SettingsView: View {
    /// The width of every page.
    static let width: CGFloat = 480

    @ObservedObject var permission: PermissionState
    @ObservedObject var shortcuts: ShortcutSettings
    @ObservedObject var general: GeneralSettings
    let about: AboutInfo
    var names: KeyNames = .live
    /// Called when the window closes.
    var onClose: () -> Void = {}

    @State private var tab: SettingsTab

    init(
        permission: PermissionState, shortcuts: ShortcutSettings, general: GeneralSettings,
        about: AboutInfo, names: KeyNames = .live, onClose: @escaping () -> Void = {},
        initialTab: SettingsTab = .general
    ) {
        self.permission = permission
        self.shortcuts = shortcuts
        self.general = general
        self.about = about
        self.names = names
        self.onClose = onClose
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsView(settings: general)
                .tabItem { label(for: .general) }
                .tag(SettingsTab.general)
            ShortcutSettingsView(settings: shortcuts, names: names)
                .tabItem { label(for: .shortcuts) }
                .tag(SettingsTab.shortcuts)
            PermissionSettingsView(state: permission)
                .tabItem { label(for: .permission) }
                .tag(SettingsTab.permission)
            AboutSettingsView(info: about)
                .tabItem { label(for: .about) }
                .tag(SettingsTab.about)
        }
        .background(SettingsWindowObserver(onClose: onClose))
    }

    private func label(for tab: SettingsTab) -> some View {
        Label {
            Text(LocalizedStringKey(tab.titleKey), bundle: .snapflare)
        } icon: {
            Image(systemName: tab.symbol)
        }
    }
}

extension SettingsView {
    /// A window for previews: nothing is read from or written to the real preferences, folders and
    /// registrations.
    static func preview(
        initialTab: SettingsTab = .general,
        permission: PermissionState = PermissionState(
            permission: .fixed(.granted)),
        shortcuts: ShortcutSettings = .preview(), general: GeneralSettings = .preview()
    ) -> SettingsView {
        SettingsView(
            permission: permission, shortcuts: shortcuts, general: general,
            about: AboutInfo(infoDictionary: [
                "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            ]), initialTab: initialTab)
    }
}

#Preview("Settings: General") {
    SettingsView.preview()
}

#Preview("Settings: Shortcuts") {
    SettingsView.preview(initialTab: .shortcuts)
}

#Preview("Settings: Permission") {
    SettingsView.preview(
        initialTab: .permission,
        permission: PermissionState(permission: .fixed(.denied)))
}

#Preview("Settings: About") {
    SettingsView.preview(initialTab: .about)
}

#Preview("Settings: Shortcuts, dark") {
    SettingsView.preview(initialTab: .shortcuts)
        .preferredColorScheme(.dark)
}

#Preview("Settings: Permission, Simplified Chinese") {
    SettingsView.preview(
        initialTab: .permission,
        permission: PermissionState(permission: .fixed(.denied))
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
