import AppKit
import Testing

@testable import SnapFlare

/// A menu bar that is not there: it records what was put up and taken down.
@MainActor
private final class FakeStatus: MenuBarStatus {
    var shown: [NSMenu] = []
    var hides = 0

    func show(_ menu: NSMenu) { shown.append(menu) }
    func hide() { hides += 1 }
}

/// What the controller was asked to do, and the shortcuts it builds the menu from.
@MainActor
private final class World {
    var performed: [MenuBarAction] = []
    var shortcuts: [HotKeyAction: HotKeyBinding] = [
        .region: .region, .fullScreen: .fullScreen, .recents: .recents,
    ]
}

@MainActor
@Suite("MenuBarController")
struct MenuBarControllerTests {
    private let status = FakeStatus()
    private let world = World()

    private func make() -> MenuBarController {
        let world = world
        return MenuBarController(
            status: status,
            model: {
                MenuBarMenu.make(shortcuts: world.shortcuts, name: { $0.displayString })
            },
            equivalent: { MenuBarKeyEquivalent.string(for: $0, typed: Self.typed) },
            perform: { world.performed.append($0) },
            dispatch: { $0() })
    }

    /// What a key types, as a US layout answers: enough for the keys these tests use.
    private static func typed(_ keyCode: UInt32) -> String? {
        let letters: [UInt32: String] = [0x00: "a", 0x01: "s", 0x02: "d", 0x0F: "r"]
        return letters[keyCode]
    }

    private func menu() throws -> NSMenu {
        try #require(status.shown.last)
    }

    @Test("the switch puts the icon up and takes it down, once each")
    func visibility() {
        let controller = make()
        #expect(status.shown.isEmpty)
        #expect(status.hides == 0)

        controller.setVisible(true)
        controller.setVisible(true)
        #expect(status.shown.count == 1)

        controller.setVisible(false)
        controller.setVisible(false)
        #expect(status.hides == 1)

        controller.setVisible(true)
        #expect(status.shown.count == 2)
    }

    @Test("the menu holds the seven items and the two separators of the model")
    func content() throws {
        let controller = make()
        controller.setVisible(true)
        let menu = try menu()

        #expect(menu.items.count == 9)
        #expect(menu.items.filter(\.isSeparatorItem).count == 2)
        #expect(menu.items[4].isSeparatorItem)
        #expect(menu.items[6].isSeparatorItem)
        #expect(
            menu.items.compactMap(MenuBarKeyMenu.action(of:)) == MenuBarAction.allCases)
        for item in menu.items where !item.isSeparatorItem {
            let action = try #require(MenuBarKeyMenu.action(of: item))
            #expect(item.image != nil, "\(action)")
            #expect(item.image?.isTemplate == true, "\(action)")
            #expect(item.target === controller)
        }
    }

    @Test("each item does what its own action says")
    func dispatch() throws {
        let controller = make()
        controller.setVisible(true)
        for item in try menu().items where !item.isSeparatorItem {
            controller.chosen(item)
        }
        #expect(world.performed == MenuBarAction.allCases)
    }

    @Test("the action waits for the menu to finish: it does not run inside the click")
    func actionIsDeferred() throws {
        // What the app does: the work is handed to the next turn, not run in the click.
        var waiting: [(@MainActor () -> Void)] = []
        let world = world
        let controller = MenuBarController(
            status: status,
            model: { MenuBarMenu.make(shortcuts: world.shortcuts, name: { $0.displayString }) },
            equivalent: { MenuBarKeyEquivalent.string(for: $0, typed: Self.typed) },
            perform: { world.performed.append($0) },
            dispatch: { waiting.append($0) })
        controller.setVisible(true)

        controller.chosen(try menu().items[0])
        #expect(world.performed.isEmpty)
        #expect(waiting.count == 1)

        waiting[0]()
        #expect(world.performed == [.capture])
    }

    @Test("an item that stands for nothing does nothing")
    func unknownItem() {
        let controller = make()
        controller.setVisible(true)
        controller.chosen(NSMenuItem(title: "x", action: nil, keyEquivalent: ""))
        #expect(world.performed.isEmpty)
    }

    @Test("the keys of the captures are shown but not answered; Settings and Quit answer theirs")
    func keyEquivalent() throws {
        let controller = make()
        controller.setVisible(true)
        let menu = try #require(status.shown.last as? MenuBarKeyMenu)

        // Capture shows ⌃⌥A, and the menu declines that press.
        let capture = menu.items[0]
        #expect(capture.keyEquivalent == "a")
        #expect(capture.keyEquivalentModifierMask == [.control, .option])
        let press = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.control, .option], timestamp: 0,
                windowNumber: 0, context: nil, characters: "a", charactersIgnoringModifiers: "a",
                isARepeat: false, keyCode: 0))
        #expect(menu.item(matching: press) === capture)
        #expect(menu.performKeyEquivalent(with: press) == false)
        #expect(world.performed.isEmpty)

        // Settings and Quit have keys of their own, which the menu does answer.
        #expect(menu.items[7].keyEquivalent == ",")
        #expect(menu.items[7].keyEquivalentModifierMask == [.command])
        #expect(menu.items[8].keyEquivalent == "q")
        #expect(MenuBarKeyMenu.answers(menu.items[7]))
        #expect(MenuBarKeyMenu.answers(menu.items[8]))
        #expect(MenuBarKeyMenu.answers(capture) == false)
    }

    @Test("a shortcut the user removed leaves the item with no key at all")
    func clearedShortcut() throws {
        let controller = make()
        controller.setVisible(true)
        world.shortcuts = [:]
        controller.menuNeedsUpdate(try menu())

        let menu = try menu()
        #expect(menu.items[0].keyEquivalent.isEmpty)
        // Settings and Quit keep theirs.
        #expect(menu.items[7].keyEquivalent == ",")
        #expect(menu.items[8].keyEquivalent == "q")
    }

    @Test("the menu is built again when it is about to open, so a new shortcut shows at once")
    func rebuiltOnOpen() throws {
        let controller = make()
        controller.setVisible(true)
        world.shortcuts[.region] = HotKeyBinding(keyCode: 0x01, modifiers: [.command, .shift])
        controller.menuNeedsUpdate(try menu())

        let item = try menu().items[0]
        #expect(item.keyEquivalent == "s")
        #expect(item.keyEquivalentModifierMask == [.command, .shift])
    }

    @Test("the modifiers of the item are the ones the user holds")
    func modifierFlags() {
        #expect(MenuBarController.flags([.control, .option]) == [.control, .option])
        #expect(MenuBarController.flags([.command, .shift]) == [.command, .shift])
        #expect(MenuBarController.flags([]) == [])
    }

    @Test("a function key with no modifier is one character to the menu, not the words F1")
    func functionKey() throws {
        // What the product owner has: capture on F1, with nothing held (ADR-038).
        world.shortcuts[.region] = HotKeyBinding(keyCode: 122, modifiers: [])
        let controller = make()
        controller.setVisible(true)

        let item = try menu().items[0]
        let f1 = String(Character(UnicodeScalar(UInt32(NSF1FunctionKey))!))
        #expect(item.keyEquivalent == f1)
        #expect(item.keyEquivalent != "f1")
        #expect(item.keyEquivalentModifierMask == [])
    }
}
