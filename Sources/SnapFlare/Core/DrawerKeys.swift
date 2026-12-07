import Foundation

/// What a key of the drawer asks for.
enum DrawerCommand: Hashable, Sendable {
    /// Move the selection one tile, a page, or to the end of the row.
    case previous, next, pageBack, pageForward, first, last
    /// What can be done with the selected tile.
    case copy, edit, pin, delete
    /// Show the selected tile large (a peek, F-013 "空格预览"), or take that away.
    case peek
    /// Fold the drawer away, or the preview first when there is one.
    case close
}

/// One key that the drawer takes from every application for as long as it is open.
///
/// The drawer never becomes the front application, so its keys cannot come to it as key events.
/// It registers them as global hot keys instead, while it is open and not a moment longer (F-013,
/// TD-5).
struct DrawerKey: Hashable, Sendable {
    let binding: HotKeyBinding
    let command: DrawerCommand
    /// Whether holding the key repeats the command. A registered hot key is pressed once and
    /// released once, so the drawer repeats these itself.
    let repeats: Bool
}

/// The keys of the drawer (F-013 "键位").
enum DrawerKeys {
    // Virtual key codes of the physical keys (`kVK_…` of Carbon).
    static let returnKey: UInt32 = 0x24
    static let escape: UInt32 = 0x35
    static let delete: UInt32 = 0x33
    static let forwardDelete: UInt32 = 0x75
    static let home: UInt32 = 0x73
    static let end: UInt32 = 0x77
    static let leftArrow: UInt32 = 0x7B
    static let rightArrow: UInt32 = 0x7C
    static let letterC: UInt32 = 0x08
    static let letterE: UInt32 = 0x0E
    static let letterP: UInt32 = 0x23
    static let space: UInt32 = 0x31

    /// The keys that do something with no modifier held.
    private static let plain: [DrawerKey] = [
        key(leftArrow, [], .previous, repeats: true),
        key(rightArrow, [], .next, repeats: true),
        key(home, [], .first),
        key(end, [], .last),
        key(returnKey, [], .copy),
        key(letterE, [], .edit),
        key(letterP, [], .pin),
        key(space, [], .peek),
        key(delete, [], .delete),
        key(forwardDelete, [], .delete),
        key(escape, [], .close),
    ]

    /// The keys that need a modifier: Command and Option with the arrows, and the familiar
    /// Command combinations for copy and for delete.
    private static let modified: [DrawerKey] = [
        key(letterC, .command, .copy),
        key(returnKey, .command, .edit),
        key(leftArrow, .option, .pageBack, repeats: true),
        key(rightArrow, .option, .pageForward, repeats: true),
        key(leftArrow, .command, .first),
        key(rightArrow, .command, .last),
        key(delete, .command, .delete),
    ]

    /// Every key of the drawer, in the order they are registered.
    ///
    /// The hand that has just pressed the key that opens the drawer is usually still holding its
    /// modifiers when it reaches for the first arrow key, and then the system sees "Control,
    /// Option and Right", not "Right". So each key that needs no modifier comes again with the
    /// modifiers of `trigger` (M8.0 measured that without them the first press is lost and goes
    /// to the application in front). A combination that is already in the table keeps what it
    /// does there.
    static func table(trigger: HotKeyBinding.Modifiers) -> [DrawerKey] {
        var keys = plain + modified
        if !trigger.isEmpty {
            keys += plain.map {
                key($0.binding.keyCode, trigger, $0.command, repeats: $0.repeats)
            }
        }
        var seen: Set<HotKeyBinding> = []
        return keys.filter { seen.insert($0.binding).inserted }
    }

    private static func key(
        _ code: UInt32, _ modifiers: HotKeyBinding.Modifiers, _ command: DrawerCommand,
        repeats: Bool = false
    ) -> DrawerKey {
        DrawerKey(
            binding: HotKeyBinding(keyCode: code, modifiers: modifiers), command: command,
            repeats: repeats)
    }
}
