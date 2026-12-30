import AppKit

/// Where the menu lives: an icon in the system's menu bar. A protocol of two calls, so a test can
/// watch what is put up and taken down without a menu bar (F-022).
@MainActor
protocol MenuBarStatus: AnyObject {
    /// Puts the icon up, with this menu behind a click on it.
    func show(_ menu: NSMenu)
    /// Takes the icon down.
    func hide()
}

/// The real thing: a status item whose picture is our own mark, as a template so the menu bar
/// gives it its own color, light or dark. The asset carries a dark variant whose thin lines are
/// strengthened; the catalog picks the variant by the appearance the menu bar draws with, so no
/// appearance is judged here (F-022, `m11-6-menubar-mark`).
@MainActor
final class MenuBarStatusItem: MenuBarStatus {
    /// The mark's name in the asset catalog.
    static let imageName = "SnapFlareMenuBar"
    /// The side of the mark in points, the size it was drawn for.
    static let iconSide: CGFloat = 22

    private var item: NSStatusItem?

    /// The mark as the menu bar wants it: a template at its drawn size. The light and dark
    /// variants of the asset ride along; the system picks between them when it draws.
    static func mark() -> NSImage? {
        let image = Bundle.snapflare.image(forResource: NSImage.Name(imageName))
        image?.isTemplate = true
        image?.size = NSSize(width: iconSide, height: iconSide)
        image?.accessibilityDescription = "SnapFlare"
        return image
    }

    func show(_ menu: NSMenu) {
        let item = item ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.mark()
        item.button?.toolTip = "SnapFlare"
        item.menu = menu
        self.item = item
    }

    func hide() {
        guard let item else { return }
        self.item = nil
        NSStatusBar.system.removeStatusItem(item)
    }
}

/// A menu that answers only the keys of Settings and Quit (F-022).
///
/// The captures and the drawer show their shortcut beside them, but do not answer it: those keys
/// are global shortcuts, and a menu item that answers the same key would be a second way to fire
/// it while the app is in front. The system draws the key of an item that has one, so showing it
/// is a matter of setting it and then declining to act on it here.
final class MenuBarKeyMenu: NSMenu {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let item = item(matching: event), !MenuBarKeyMenu.answers(item) { return false }
        return super.performKeyEquivalent(with: event)
    }

    /// The item whose key this press is, if there is one.
    func item(matching event: NSEvent) -> NSMenuItem? {
        guard let typed = event.charactersIgnoringModifiers?.lowercased(), !typed.isEmpty
        else { return nil }
        let held = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return items.first {
            !$0.keyEquivalent.isEmpty && $0.keyEquivalent.lowercased() == typed
                && $0.keyEquivalentModifierMask == held
        }
    }

    /// Whether the item is one of the two that answer a key of their own.
    static func answers(_ item: NSMenuItem) -> Bool {
        action(of: item)?.isKeyEquivalent ?? false
    }

    /// What an item of this menu stands for, from what it carries. Not on the main actor: the
    /// menu is asked about a key press from wherever AppKit asks it.
    static func action(of item: NSMenuItem) -> MenuBarAction? {
        guard let raw = item.representedObject as? String else { return nil }
        return MenuBarAction(rawValue: raw)
    }
}

/// The icon in the menu bar and the menu behind it (F-022).
///
/// It owns no logic of its own: the menu is a `MenuBarMenu`, worked out from the shortcuts as
/// Settings has them now, and each item does what its shortcut does. The switch of the General
/// page is its only input: on puts the icon up, off takes it down, at once.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    /// How large the picture beside an item is, in points.
    static let iconSide: CGFloat = 16

    private let status: MenuBarStatus
    private let model: @MainActor () -> MenuBarMenu
    private let equivalent: (HotKeyBinding) -> String?
    private let perform: @MainActor (MenuBarAction) -> Void
    private let dispatch: (@escaping @MainActor () -> Void) -> Void
    private var isVisible = false
    private var menu: MenuBarKeyMenu?

    /// - Parameters:
    ///   - status: Where the icon lives; the app passes the system's menu bar.
    ///   - model: The menu as it is now, asked again each time the menu is about to open, because
    ///     the user may have changed a shortcut since it was built.
    ///   - equivalent: The character a menu item is given for a shortcut, so the system draws the
    ///     user's own key beside the item (`MenuBarKeyEquivalent`).
    ///   - perform: What an item does.
    ///   - dispatch: When the item's action runs. The menu sends it while it is still finishing
    ///     its tracking, and the system ignores a request for the front made from inside that:
    ///     a capture started there never became the front app, so it never got the crosshair.
    ///     The app runs it on the next turn of the main loop, when the menu is done; a test runs
    ///     it at once, or holds it to see that it was deferred.
    init(
        status: MenuBarStatus,
        model: @escaping @MainActor () -> MenuBarMenu,
        equivalent: @escaping (HotKeyBinding) -> String?,
        perform: @escaping @MainActor (MenuBarAction) -> Void,
        dispatch: @escaping (@escaping @MainActor () -> Void) -> Void = { work in
            Task { @MainActor in work() }
        }
    ) {
        self.status = status
        self.model = model
        self.equivalent = equivalent
        self.perform = perform
        self.dispatch = dispatch
        super.init()
    }

    /// Puts the icon up or takes it down. Nothing happens for a switch that is already as asked.
    func setVisible(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        guard visible else {
            // The menu may be open under the pointer: it goes first, so no menu is left on the
            // screen without an icon behind it.
            menu?.cancelTracking()
            menu = nil
            status.hide()
            return
        }
        let menu = MenuBarKeyMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        fill(menu)
        self.menu = menu
        status.show(menu)
    }

    /// The menu is about to open: the shortcuts may have changed since it was built.
    func menuNeedsUpdate(_ menu: NSMenu) {
        fill(menu)
    }

    /// The items of the model, in its order, with its separators.
    func fill(_ menu: NSMenu) {
        menu.removeAllItems()
        for entry in model().entries {
            switch entry {
            case .separator:
                menu.addItem(.separator())
            case .item(let item):
                menu.addItem(self.item(for: item))
            }
        }
    }

    /// One line of the menu: its name, its picture, and the key beside it.
    private func item(for item: MenuBarMenu.Item) -> NSMenuItem {
        let entry = NSMenuItem(
            title: String(
                localized: String.LocalizationValue(item.titleKey),
                bundle: .snapflare(matching: LanguageStore.shared.snapshot.uiLocale)),
            action: #selector(chosen(_:)), keyEquivalent: "")
        entry.target = self
        entry.representedObject = item.action.rawValue
        let picture = Bundle.snapflare.image(forResource: NSImage.Name(item.icon))
        picture?.isTemplate = true
        picture?.size = NSSize(width: Self.iconSide, height: Self.iconSide)
        entry.image = picture
        if let own = item.action.keyEquivalent {
            entry.keyEquivalent = own.character
            entry.keyEquivalentModifierMask = Self.flags(own.modifiers)
        } else if item.shortcut != nil, let binding = item.binding,
            let key = equivalent(binding)
        {
            // Shown, not answered: `MenuBarKeyMenu` declines the press. The character is the key
            // itself, not the words of the shortcut: F1 is one character to a menu item, not two.
            entry.keyEquivalent = key
            entry.keyEquivalentModifierMask = Self.flags(binding.modifiers)
        }
        return entry
    }

    /// The modifier keys as AppKit holds them.
    static func flags(_ modifiers: HotKeyBinding.Modifiers) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.command) { flags.insert(.command) }
        return flags
    }

    /// The item the user chose. The menu is closed on screen but still finishing its tracking,
    /// so the action runs on the next turn of the main loop (see `dispatch`).
    @objc func chosen(_ sender: NSMenuItem) {
        guard let action = MenuBarKeyMenu.action(of: sender) else { return }
        dispatch { [weak self] in self?.perform(action) }
    }
}
