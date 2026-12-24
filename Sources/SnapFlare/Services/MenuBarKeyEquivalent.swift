import AppKit
import Carbon.HIToolbox
import Foundation

/// The character a menu item is given so that the system draws the user's shortcut beside it
/// (F-022).
///
/// A menu item takes one character, not the words of a shortcut: a letter is that letter, and a
/// key that types nothing is the character AppKit draws as its symbol — F1, an arrow, the space
/// bar. Handing it the text "F1" draws an "F", which is what a user with F1 as their capture
/// shortcut saw. So the key code is mapped here, and the modifiers go to the item separately.
///
/// Nothing here reads the keyboard: what a key types comes from the caller (`KeyNames`), so a test
/// needs no real keyboard.
enum MenuBarKeyEquivalent {
    /// The character for a shortcut, or nil when there is none to give: a key the layout has no
    /// name for and this map does not know.
    ///
    /// - Parameters:
    ///   - binding: The shortcut as the user set it.
    ///   - typed: What the key types with no modifier held, on the layout the system uses for
    ///     shortcuts; nil for a key that types nothing.
    static func string(for binding: HotKeyBinding, typed: (UInt32) -> String?) -> String? {
        if let index = HotKeyBinding.functionKeys.firstIndex(of: binding.keyCode) {
            return character(NSF1FunctionKey + index)
        }
        if let fixed = fixed[binding.keyCode] { return fixed }
        guard let typed = typed(binding.keyCode), typed.count == 1 else { return nil }
        return typed.lowercased()
    }

    /// The character AppKit draws for a function key: F1 to F20 are one after another.
    private static func character(_ code: Int) -> String? {
        guard let scalar = UnicodeScalar(UInt32(code)) else { return nil }
        return String(Character(scalar))
    }

    /// Keys that type nothing a shortcut could show, and the character a menu item draws for them.
    private static let fixed: [UInt32: String] = [
        UInt32(kVK_Return): "\r",
        UInt32(kVK_Tab): "\t",
        UInt32(kVK_Space): " ",
        UInt32(kVK_Delete): "\u{8}",
        UInt32(kVK_Escape): "\u{1b}",
        UInt32(kVK_ANSI_KeypadEnter): "\u{3}",
        UInt32(kVK_LeftArrow): scalar(NSLeftArrowFunctionKey),
        UInt32(kVK_RightArrow): scalar(NSRightArrowFunctionKey),
        UInt32(kVK_UpArrow): scalar(NSUpArrowFunctionKey),
        UInt32(kVK_DownArrow): scalar(NSDownArrowFunctionKey),
        UInt32(kVK_Home): scalar(NSHomeFunctionKey),
        UInt32(kVK_End): scalar(NSEndFunctionKey),
        UInt32(kVK_PageUp): scalar(NSPageUpFunctionKey),
        UInt32(kVK_PageDown): scalar(NSPageDownFunctionKey),
        UInt32(kVK_ForwardDelete): scalar(NSDeleteFunctionKey),
        UInt32(kVK_ANSI_KeypadClear): scalar(NSClearLineFunctionKey),
    ]

    private static func scalar(_ code: Int) -> String {
        character(code) ?? ""
    }
}
