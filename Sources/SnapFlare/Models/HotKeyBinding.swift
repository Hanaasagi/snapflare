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

    /// Capture, which starts with a region and can switch to a scrolling capture: Control-Option-A.
    static let region = HotKeyBinding(keyCode: 0x00, modifiers: [.control, .option])

    /// Full-screen capture: Control-Option-D.
    static let fullScreen = HotKeyBinding(keyCode: 0x02, modifiers: [.control, .option])

    /// The drawer of the recent screenshots: Control-Option-R.
    static let recents = HotKeyBinding(keyCode: 0x0F, modifiers: [.control, .option])

    /// The key codes of F1 to F20, in the order of their names. `KeyNames` holds the names, and
    /// the two lists have to agree; a test reads each of these through it.
    static let functionKeys: [UInt32] = [
        0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D,  // F1 to F10
        0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A,  // F11 to F20
    ]

    /// Whether the binding can be a global shortcut: it holds one of command, control and option,
    /// or its key is one of F1 to F20 (F-009, ADR-038).
    ///
    /// A key that types something needs one of those three: with shift alone, or with nothing, the
    /// shortcut would fire on ordinary typing. A function key types nothing, so it needs none of
    /// them. Whether a press of F1 to F12 arrives at all is the machine's business, not this
    /// rule's: with "Use F1, F2, etc. keys as standard function keys" turned off they are the
    /// brightness and volume keys, and the system keeps every press of them (measured by the probe
    /// of 2026-12-09, ADR-038).
    var isAcceptable: Bool {
        !modifiers.isDisjoint(with: [.command, .control, .option])
            || Self.functionKeys.contains(keyCode)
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
        modifiers.symbols + (Self.keyNames[keyCode] ?? "Key \(keyCode)")
    }

    /// The letter keys of the ANSI layout and F1 to F20, keyed by virtual key code. Other keys
    /// show their code.
    private static let keyNames: [UInt32: String] = {
        var names: [UInt32: String] = [
            0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G", 0x06: "Z",
            0x07: "X", 0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q", 0x0D: "W", 0x0E: "E",
            0x0F: "R", 0x10: "Y", 0x11: "T", 0x1F: "O", 0x20: "U", 0x22: "I", 0x23: "P",
            0x25: "L", 0x26: "J", 0x28: "K", 0x2D: "N", 0x2E: "M",
        ]
        for (index, keyCode) in functionKeys.enumerated() { names[keyCode] = "F\(index + 1)" }
        return names
    }()
}
