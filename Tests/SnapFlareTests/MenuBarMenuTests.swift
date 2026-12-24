import Foundation
import Testing

@testable import SnapFlare

/// The menu of the menu bar icon as a plain value (F-022): what it holds, in what order, and which
/// key it shows beside each item. Nothing here needs a menu bar.
@Suite("MenuBarMenu")
struct MenuBarMenuTests {
    /// The shortcuts of a fresh install: the window and the scrolling capture have none.
    private static let defaults: [HotKeyAction: HotKeyBinding] = [
        .region: .region, .fullScreen: .fullScreen, .recents: .recents,
    ]

    private func make(
        shortcuts: [HotKeyAction: HotKeyBinding] = defaults
    ) -> MenuBarMenu {
        MenuBarMenu.make(shortcuts: shortcuts, name: { $0.displayString })
    }

    @Test("the seven items are in the order of the specification, in three groups")
    func order() {
        let menu = make()
        #expect(
            menu.items.map(\.action) == [
                .capture, .fullScreen, .window, .scroll, .recents, .settings, .quit,
            ])
        #expect(
            menu.entries == [
                .item(menu.items[0]), .item(menu.items[1]), .item(menu.items[2]),
                .item(menu.items[3]),
                .separator,
                .item(menu.items[4]),
                .separator,
                .item(menu.items[5]), .item(menu.items[6]),
            ])
    }

    @Test("each item shows the shortcut the user has now, not the default")
    func hints() {
        let custom = HotKeyBinding(keyCode: 0x01, modifiers: [.command, .shift])
        let menu = make(shortcuts: [.region: custom, .recents: .recents])

        #expect(menu.items[0].shortcut == custom.displayString)
        #expect(menu.items[0].shortcut != HotKeyBinding.region.displayString)
        // An action missing from the dictionary has no key to show.
        #expect(menu.items[1].shortcut == nil)
        #expect(menu.items[4].shortcut == HotKeyBinding.recents.displayString)
    }

    @Test("a shortcut the user removed leaves nothing beside the item")
    func cleared() {
        let menu = make(shortcuts: [:])
        for item in menu.items where item.action.hotKey != nil {
            #expect(item.shortcut == nil, "\(item.action)")
        }
        // Settings and Quit keep their own keys: no global shortcut holds them.
        #expect(menu.items[5].shortcut == "⌘,")
        #expect(menu.items[6].shortcut == "⌘Q")
    }

    @Test("the window and the scrolling capture show no key until the user sets one")
    func noDefault() {
        let menu = make()
        #expect(menu.items[2].shortcut == nil)
        #expect(menu.items[3].shortcut == nil)

        let set = make(shortcuts: [.window: .init(keyCode: 0x0D, modifiers: [.control, .option])])
        #expect(set.items[2].shortcut == "⌃⌥W")
    }

    @Test("only Settings and Quit answer a key of their own")
    func equivalents() {
        for action in MenuBarAction.allCases {
            #expect(action.isKeyEquivalent == (action == .settings || action == .quit))
            #expect((action.keyEquivalent != nil) == action.isKeyEquivalent)
        }
        #expect(MenuBarAction.settings.keyEquivalent?.character == ",")
        #expect(MenuBarAction.quit.keyEquivalent?.character == "q")
        #expect(MenuBarAction.settings.keyEquivalent?.modifiers == [.command])
    }

    @Test("every action has a name in the catalog and a picture, and six of them a shortcut")
    func namesAndPictures() {
        let expected: [MenuBarAction: (String, String, HotKeyAction?)] = [
            .capture: ("menuBar.capture", "menu.capture", .region),
            .fullScreen: ("menuBar.fullScreen", "menu.fullScreen", .fullScreen),
            .window: ("menuBar.window", "menu.window", .window),
            .scroll: ("menuBar.scroll", "menu.scroll", .scroll),
            .recents: ("menuBar.recents", "menu.recents", .recents),
            .settings: ("menuBar.settings", "menu.settings", nil),
            .quit: ("menuBar.quit", "menu.quit", nil),
        ]
        #expect(Set(expected.keys) == Set(MenuBarAction.allCases))
        for action in MenuBarAction.allCases {
            let want = expected[action]
            #expect(action.titleKey == want?.0)
            #expect(action.icon == want?.1)
            #expect(action.hotKey == want?.2)
        }
    }

    @Test("the key beside an item is written by the caller, so it follows the keyboard layout")
    func namesComeFromTheCaller() {
        let menu = MenuBarMenu.make(shortcuts: Self.defaults, name: { _ in "⌃⌥Y" })
        #expect(menu.items[0].shortcut == "⌃⌥Y")
        #expect(menu.items[1].shortcut == "⌃⌥Y")
        #expect(menu.items[4].shortcut == "⌃⌥Y")
    }
}
