import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// How the keys of a shortcut are named on screen (F-009).
///
/// A key that types a character is named after what it types on the keyboard layout the system
/// uses for shortcuts: on a German keyboard the key that is Z on a US keyboard reads "Y". A key
/// that types nothing has a fixed symbol. The layout is a closure, so tests need no real keyboard;
/// the real one has to be asked on the main thread.
@MainActor
struct KeyNames {
    /// What a key types with no modifier held, or nil when the layout has no answer for it.
    let character: (UInt32) -> String?
    /// The word for the space bar, in the language of the app.
    let space: () -> String

    /// The shortcut as the user reads it: the modifiers in the macOS order, then the key.
    func string(for binding: HotKeyBinding) -> String {
        binding.modifiers.symbols + name(of: binding.keyCode)
    }

    /// The name of one key; "Key N", with the key code, when there is no better one.
    func name(of keyCode: UInt32) -> String {
        if let symbol = Self.fixedNames[keyCode] { return symbol }
        if keyCode == UInt32(kVK_Space) { return space() }
        if let typed = character(keyCode), let shown = Self.shown(typed) { return shown }
        return "Key \(keyCode)"
    }

    /// Keys that type no character a shortcut could show, by virtual key code.
    private static let fixedNames: [UInt32: String] = {
        var names: [Int: String] = [
            kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_Escape: "⎋", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_ANSI_KeypadClear: "⌧", kVK_ANSI_KeypadEnter: "⌤",
        ]
        let functionKeys = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19,
            kVK_F20,
        ]
        for (index, keyCode) in functionKeys.enumerated() {
            names[keyCode] = "F\(index + 1)"
        }
        return Dictionary(uniqueKeysWithValues: names.map { (UInt32($0.key), $0.value) })
    }()

    /// Control characters and blanks are what a layout answers for keys that type nothing.
    private static let notAName = CharacterSet.controlCharacters.union(.whitespacesAndNewlines)

    /// What a key types, as it is written in a shortcut: in capitals, unless capitalizing would
    /// change the number of characters ("ß" would become "SS"). Nil when it is not a name.
    private static func shown(_ typed: String) -> String? {
        guard !typed.isEmpty, typed.unicodeScalars.allSatisfy({ !notAName.contains($0) }) else {
            return nil
        }
        let capitals = typed.uppercased()
        return capitals.count == typed.count ? capitals : typed
    }
}

extension KeyNames {
    /// The real keyboard layout and the language of the app.
    static let live = KeyNames(
        character: { keyCode in LiveKeyboardLayout.character(for: keyCode) },
        space: { String(localized: "settings.key.space", bundle: .snapflare) })
}

/// The keyboard layout the system uses for shortcuts: the current ASCII-capable layout, so that a
/// user who types in another script still reads Latin letters in a shortcut, as in System
/// Settings.
@MainActor
private enum LiveKeyboardLayout {
    /// What the key types with no modifier held; nil when the layout cannot say.
    static func character(for keyCode: UInt32) -> String? {
        guard
            let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?
                .takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = unsafeBitCast(property, to: CFData.self)
        guard let bytes = CFDataGetBytePtr(data) else { return nil }

        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let keyboardType = CGEventSource(stateID: .hidSystemState)?.keyboardType ?? 0
        let status = bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            UCKeyTranslate(
                layout, UInt16(truncatingIfNeeded: keyCode), UInt16(kUCKeyActionDisplay), 0,
                keyboardType, OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys,
                characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }
}
