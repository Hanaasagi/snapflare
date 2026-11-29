import Foundation

/// A global keyboard shortcut: a physical key plus modifier keys.
///
/// A plain value, so Settings can later let the user edit it, store it, and register it again.
struct HotKeyBinding: Hashable, Sendable {
    struct Modifiers: OptionSet, Hashable, Sendable {
        let rawValue: UInt8

        static let control = Modifiers(rawValue: 1 << 0)
        static let option = Modifiers(rawValue: 1 << 1)
        static let shift = Modifiers(rawValue: 1 << 2)
        static let command = Modifiers(rawValue: 1 << 3)
    }

    /// Virtual key code of the physical key, for example 0x02 for the D key (`kVK_ANSI_D`).
    let keyCode: UInt32
    let modifiers: Modifiers

    /// Region capture: Control-Option-A.
    static let region = HotKeyBinding(keyCode: 0x00, modifiers: [.control, .option])

    /// Window capture: Control-Option-S.
    static let window = HotKeyBinding(keyCode: 0x01, modifiers: [.control, .option])

    /// Full-screen capture: Control-Option-D.
    static let fullScreen = HotKeyBinding(keyCode: 0x02, modifiers: [.control, .option])

    /// Scrolling capture: Control-Option-F.
    static let scroll = HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option])

    /// Whether the binding holds one of command, control and option. A global shortcut needs one
    /// of them: with shift alone, or with nothing, it would fire on ordinary typing.
    var hasRequiredModifier: Bool {
        !modifiers.isDisjoint(with: [.command, .control, .option])
    }
}

extension HotKeyBinding.Modifiers {
    /// The modifier symbols in the order macOS writes them: control, option, shift, command.
    /// Example: "⌃⌥".
    var symbols: String {
        var text = ""
        if contains(.control) { text += "⌃" }
        if contains(.option) { text += "⌥" }
        if contains(.shift) { text += "⇧" }
        if contains(.command) { text += "⌘" }
        return text
    }
}

extension HotKeyBinding {
    /// The shortcut as macOS writes it, modifiers first. Example: "⌃⌥D".
    ///
    /// The key is named as on a US keyboard, so the text never depends on the machine; it is for
    /// logs and tests. What the user reads on screen comes from `KeyNames`, which follows the
    /// keyboard layout.
    var displayString: String {
        modifiers.symbols + (Self.letterNames[keyCode] ?? "Key \(keyCode)")
    }

    /// Letter keys of the ANSI layout, keyed by virtual key code. Other keys show their code.
    private static let letterNames: [UInt32: String] = [
        0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G", 0x06: "Z", 0x07: "X",
        0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q", 0x0D: "W", 0x0E: "E", 0x0F: "R", 0x10: "Y",
        0x11: "T", 0x1F: "O", 0x20: "U", 0x22: "I", 0x23: "P", 0x25: "L", 0x26: "J", 0x28: "K",
        0x2D: "N", 0x2E: "M",
    ]
}
