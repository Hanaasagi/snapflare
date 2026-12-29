import AppKit
import SwiftUI

/// The pages of the Settings window, in sidebar order (F-009, M11.10 v2). Four pages: the old
/// standalone Permission page moved into General as a group. Quit is a fixed action at the foot of
/// the sidebar, not a page.
enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case general
    case saveHistory
    case shortcuts
    case about

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .general: "settings.tab.general"
        case .saveHistory: "settings.tab.saveHistory"
        case .shortcuts: "settings.tab.shortcuts"
        case .about: "settings.tab.about"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .saveHistory: "folder"
        case .shortcuts: "keyboard"
        case .about: "info.circle"
        }
    }

    /// Maps a saved page identifier to a page. The old "permission" page lands on General (where
    /// the permission row now lives); anything unknown falls back to General.
    static func from(saved: String?) -> SettingsPage {
        switch saved {
        case "saveHistory": .saveHistory
        case "shortcuts": .shortcuts
        case "about": .about
        default: .general
        }
    }
}

/// The content of the Settings window (F-009, M11.10 v2): a fixed 660 × 420 window whose system
/// sidebar (Liquid Glass on macOS 26, when built with the real SDK stamp) reaches the top-left so
/// the window buttons sit on the glass. The native window toolbar is left in place (not hidden):
/// hiding it pulls the sidebar's top below the title-bar region, off the glass (measured by the
/// 2026-12-29 sidebar probe, F-27 vs D-27). The page name is still drawn in the content, left-aligned
/// with the rows.
///
/// Reopening, the Space it comes to and giving the keyboard back are unchanged (ADR-016, ADR-049,
/// ADR-059). The shell is a `NavigationSplitView` with a sidebar `List` — the combination that
/// carries the system glass (a plain `HStack` sidebar renders flat, measured by the M11.10 probe).
/// `SettingsWindowController` owns the window and pins it to 660 × 420 with a hidden title bar and
/// no minimize or zoom.
struct SettingsView: View {
    static let width: CGFloat = 660
    static let contentHeight: CGFloat = 420
    static let sidebarWidth: CGFloat = 160
    static let detailWidth: CGFloat = 500

    @ObservedObject var permission: PermissionState
    @ObservedObject var shortcuts: ShortcutSettings
    @ObservedObject var general: GeneralSettings
    let about: AboutInfo
    var names: KeyNames = .live
    /// Reports the selected page so the window controller can keep the window title in step.
    var onPageChange: (SettingsPage) -> Void = { _ in }

    @State private var page: SettingsPage
    /// Kept at `.all`: dragging the divider must never collapse the sidebar, because the page
    /// title is drawn in the content and a collapsed sidebar would put it under the window
    /// buttons. Any attempt to collapse is snapped back.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(
        permission: PermissionState, shortcuts: ShortcutSettings, general: GeneralSettings,
        about: AboutInfo, names: KeyNames = .live,
        initialPage: SettingsPage = .general,
        onPageChange: @escaping (SettingsPage) -> Void = { _ in }
    ) {
        self.permission = permission
        self.shortcuts = shortcuts
        self.general = general
        self.about = about
        self.names = names
        self.onPageChange = onPageChange
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SettingsSidebar(selection: $page, permission: permission, quit: { general.quit() })
                // Draggable, bounded: the sidebar can be widened by dragging the divider, up to
                // a cap that keeps the detail usable (the layout is checked at both extremes).
                .navigationSplitViewColumnWidth(min: 150, ideal: Self.sidebarWidth, max: 300)
                // No sidebar toggle: collapsing the sidebar leaves the in-content page title under
                // the window buttons (the layout the product owner saw broken). The toolbar stays
                // because the language picker is in it, so the sidebar glass still reaches the top.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            SettingsDetail(
                page: page, permission: permission, shortcuts: shortcuts, general: general,
                about: about, names: names
            )
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: columnVisibility) { _, new in
            if new != .all { columnVisibility = .all }
        }
        // The language picker at the top-right of the window, on every page (F-009, M11.10).
        // On the split view, not the detail: on the detail it lands at the detail's leading edge.
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                LanguageToolbarPicker(store: general.language)
            }
        }
        .onAppear { onPageChange(page) }
        .onChange(of: page) { _, new in onPageChange(new) }
    }
}

/// The left sidebar: the four pages in a native sidebar list, with Quit fixed at the foot. The
/// General page carries an orange dot when Screen Recording is confirmed missing.
struct SettingsSidebar: View {
    @Binding var selection: SettingsPage
    @ObservedObject var permission: PermissionState
    var quit: () -> Void

    var body: some View {
        List(selection: $selection) {
            ForEach(SettingsPage.allCases) { page in
                HStack(spacing: 8) {
                    Image(systemName: page.symbol)
                        .font(.system(size: 16))
                        .frame(width: 16)
                    Text(LocalizedStringKey(page.titleKey), bundle: .snapflare)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if page == .general, permission.status == .denied {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel(
                                Text("settings.permission.badge.a11y", bundle: .snapflare))
                    }
                }
                .tag(page)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 18) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: quit) {
                HStack(spacing: 8) {
                    Image(systemName: "power").frame(width: 16)
                    Text("settings.general.quit.button", bundle: .snapflare)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("settings.general.quit.note", bundle: .snapflare))
            .accessibilityLabel(Text("settings.general.quit.button", bundle: .snapflare))
            .accessibilityHint(Text("settings.general.quit.note", bundle: .snapflare))
        }
    }
}

/// The right-hand page body. The page name is the native toolbar title (`navigationTitle`), so it
/// is drawn once, not again here. Every page but About scrolls when taller than the space; About
/// centers its content.
struct SettingsDetail: View {
    let page: SettingsPage
    @ObservedObject var permission: PermissionState
    @ObservedObject var shortcuts: ShortcutSettings
    @ObservedObject var general: GeneralSettings
    let about: AboutInfo
    var names: KeyNames

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(LocalizedStringKey(page.titleKey), bundle: .snapflare)
                    .font(.system(size: 17, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.leading, 20)
            .padding(.trailing, 17)
            .frame(height: 54)
            pageBody
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.settingsPage)
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder private var pageBody: some View {
        Group {
            if page == .about {
                // A ScrollView too, so the toolbar's scroll-edge stays soft (no hard separator
                // line under the title); the content fills the viewport and centers itself.
                ScrollView {
                    AboutPage(info: about)
                        .frame(maxWidth: .infinity)
                        .containerRelativeFrame(.vertical) { length, _ in length }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch page {
                        case .general: GeneralPage(settings: general, permission: permission)
                        case .saveHistory: SaveHistoryPage(settings: general)
                        case .shortcuts: ShortcutsPage(settings: shortcuts, names: names)
                        case .about: EmptyView()
                        }
                    }
                    .padding(.leading, 20)
                    .padding(.trailing, 17)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

extension SettingsView {
    static func preview(
        initialPage: SettingsPage = .general,
        permission: PermissionState = PermissionState(permission: .fixed(.granted)),
        shortcuts: ShortcutSettings = .preview(), general: GeneralSettings = .preview()
    ) -> SettingsView {
        SettingsView(
            permission: permission, shortcuts: shortcuts, general: general,
            about: AboutInfo(infoDictionary: [
                "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            ]), initialPage: initialPage)
    }
}

#Preview("Settings: General") { SettingsView.preview() }
#Preview("Settings: Save & History") { SettingsView.preview(initialPage: .saveHistory) }
#Preview("Settings: Shortcuts") { SettingsView.preview(initialPage: .shortcuts) }
#Preview("Settings: About") { SettingsView.preview(initialPage: .about) }
#Preview("Settings: General, denied") {
    SettingsView.preview(permission: PermissionState(permission: .fixed(.denied)))
}
#Preview("Settings: Shortcuts, dark") {
    SettingsView.preview(initialPage: .shortcuts).preferredColorScheme(.dark)
}
#Preview("Settings: General, Simplified Chinese") {
    SettingsView.preview().environment(\.locale, Locale(identifier: "zh-Hans"))
}
