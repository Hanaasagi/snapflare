import Foundation

/// One thing the menu of the menu bar icon does (F-022).
///
/// Six of the seven are things the app already does: the four captures and the drawer are what
/// their global shortcuts do, Settings is what opening the app again does, and Quit is what the
/// button of the General page does. The menu is another way in, not another path.
enum MenuBarAction: String, CaseIterable, Sendable {
    /// Capture, which starts with a region and can switch to a window or a scrolling capture.
    case capture
    case fullScreen
    case window
    case scroll
    /// The drawer of the recent screenshots.
    case recents
    case settings
    case quit

    /// The shortcut whose key the item shows and whose action it does; nil for Settings and Quit,
    /// which have a key of their own that no global shortcut uses.
    var hotKey: HotKeyAction? {
        switch self {
        case .capture: .region
        case .fullScreen: .fullScreen
        case .window: .window
        case .scroll: .scroll
        case .recents: .recents
        case .settings, .quit: nil
        }
    }

    /// The key of the item's name in the String Catalog.
    var titleKey: String {
        switch self {
        case .capture: "menuBar.capture"
        case .fullScreen: "menuBar.fullScreen"
        case .window: "menuBar.window"
        case .scroll: "menuBar.scroll"
        case .recents: "menuBar.recents"
        case .settings: "menuBar.settings"
        case .quit: "menuBar.quit"
        }
    }

    /// The name of the item's picture in the asset catalog. Capture is the viewfinder of the menu
    /// bar icon with a dot in the middle, so the icon and the first item say the same thing; the
    /// crop of the editor's bar stays the crop, which is what it means there.
    var icon: String {
        switch self {
        case .capture: "menu.capture"
        case .fullScreen: "menu.fullScreen"
        case .window: "menu.window"
        case .scroll: "menu.scroll"
        case .recents: "menu.recents"
        case .settings: "menu.settings"
        case .quit: "menu.quit"
        }
    }

    /// Whether the key the item shows is a key equivalent of the item itself.
    ///
    /// Only Settings and Quit answer a key. The captures and the drawer are global shortcuts, and
    /// a menu item that answers the same key would be a second way to fire it while the app is in
    /// front; their keys are shown, not answered (F-022, his answer to Q2).
    var isKeyEquivalent: Bool {
        self == .settings || self == .quit
    }

    /// The key of Settings and Quit, as a menu item takes it: what the key types, and the
    /// modifiers held with it. Nil for the items that only show a key.
    var keyEquivalent: (character: String, modifiers: HotKeyBinding.Modifiers)? {
        switch self {
        case .settings: (",", [.command])
        case .quit: ("q", [.command])
        case .capture, .fullScreen, .window, .scroll, .recents: nil
        }
    }
}

/// What the menu of the menu bar icon holds, as a plain value (F-022).
///
/// The order, the two separators, the names, the pictures and the keys shown beside the items are
/// worked out here, from the shortcuts as Settings has them now. Nothing here touches AppKit, so
/// all of it is tested without a menu bar; `MenuBarController` only renders it.
struct MenuBarMenu: Equatable {
    /// One line of the menu: an item, or a separator between groups.
    enum Entry: Equatable {
        case item(Item)
        case separator
    }

    struct Item: Equatable {
        let action: MenuBarAction
        /// The shortcut as the user reads it, or nil when there is none to show: the user removed
        /// it, or the action has no default and they never set one.
        let shortcut: String?
        /// The binding behind it, for the menu item that shows it; nil for Settings and Quit,
        /// whose key is their own, and for an action that has no shortcut.
        let binding: HotKeyBinding?

        var titleKey: String { action.titleKey }
        var icon: String { action.icon }
        var isKeyEquivalent: Bool { action.isKeyEquivalent }
    }

    let entries: [Entry]

    /// The items, without the separators.
    var items: [Item] {
        entries.compactMap { if case .item(let item) = $0 { return item } else { return nil } }
    }

    /// The menu as it is now.
    ///
    /// - Parameters:
    ///   - shortcuts: The bindings of the actions that have one, as Settings has them.
    ///   - name: How a binding is written on screen; the app passes `KeyNames`, which follows the
    ///     keyboard layout, and a test passes whatever it wants to read.
    static func make(
        shortcuts: [HotKeyAction: HotKeyBinding],
        name: (HotKeyBinding) -> String
    ) -> MenuBarMenu {
        func item(_ action: MenuBarAction) -> Entry {
            .item(
                Item(
                    action: action,
                    shortcut: shown(action, shortcuts: shortcuts, name: name),
                    binding: action.hotKey.flatMap { shortcuts[$0] }))
        }
        return MenuBarMenu(entries: [
            item(.capture), item(.fullScreen), item(.window), item(.scroll),
            .separator,
            item(.recents),
            .separator,
            item(.settings), item(.quit),
        ])
    }

    /// The key shown beside an item: the user's own for the captures and the drawer, the fixed one
    /// for Settings and Quit.
    private static func shown(
        _ action: MenuBarAction, shortcuts: [HotKeyAction: HotKeyBinding],
        name: (HotKeyBinding) -> String
    ) -> String? {
        if let own = action.keyEquivalent {
            return own.modifiers.symbols + own.character.uppercased()
        }
        guard let kind = action.hotKey, let binding = shortcuts[kind] else { return nil }
        return name(binding)
    }
}
