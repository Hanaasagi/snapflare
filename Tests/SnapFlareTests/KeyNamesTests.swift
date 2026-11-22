import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// The layout is a table of the test's own, so none of these reads the real keyboard, except the
/// last test, which only checks that the real layout answers.
@MainActor
@Suite("KeyNames")
struct KeyNamesTests {
    /// A layout where the keys of `table` type their character and every other key types nothing.
    private static func names(_ table: [Int: String] = [:], space: String = "Space") -> KeyNames {
        KeyNames(character: { table[Int($0)] }, space: { space })
    }

    private static func binding(_ keyCode: Int, _ modifiers: HotKeyBinding.Modifiers = [])
        -> HotKeyBinding
    {
        HotKeyBinding(keyCode: UInt32(keyCode), modifiers: modifiers)
    }

    @Test("a shortcut is written with the modifiers in the macOS order, then the key")
    func modifiersThenKey() {
        let names = Self.names([kVK_ANSI_D: "d"])

        #expect(
            names.string(for: Self.binding(kVK_ANSI_D, [.command, .shift, .option, .control]))
                == "⌃⌥⇧⌘D")
        #expect(names.string(for: Self.binding(kVK_ANSI_D, [.command])) == "⌘D")
    }

    @Test("a key that types a character is named after what the layout says it types")
    func charactersComeFromTheLayout() {
        // The German layout swaps the keys that are Y and Z on a US keyboard.
        let german = Self.names([kVK_ANSI_Y: "z", kVK_ANSI_Z: "y", kVK_ANSI_Minus: "ß"])

        #expect(german.string(for: Self.binding(kVK_ANSI_Y, [.command])) == "⌘Z")
        #expect(german.string(for: Self.binding(kVK_ANSI_Z, [.command])) == "⌘Y")
        // Capitalizing must not turn one character into two ("ß" would become "SS").
        #expect(german.string(for: Self.binding(kVK_ANSI_Minus, [.command])) == "⌘ß")
    }

    @Test("digits and symbols are named by the layout too")
    func digitsAndSymbols() {
        let names = Self.names([kVK_ANSI_1: "1", kVK_ANSI_Equal: "=", kVK_ANSI_Keypad1: "1"])

        #expect(names.string(for: Self.binding(kVK_ANSI_1, [.command])) == "⌘1")
        #expect(names.string(for: Self.binding(kVK_ANSI_Equal, [.command])) == "⌘=")
        // A keypad key is the same shortcut by another physical key, and reads the same.
        #expect(names.string(for: Self.binding(kVK_ANSI_Keypad1, [.command])) == "⌘1")
    }

    @Test(
        "a key that types no character has a fixed symbol, whatever the layout says",
        arguments: [
            (kVK_Return, "↩"), (kVK_Tab, "⇥"), (kVK_Delete, "⌫"), (kVK_ForwardDelete, "⌦"),
            (kVK_Escape, "⎋"), (kVK_Home, "↖"), (kVK_End, "↘"), (kVK_PageUp, "⇞"),
            (kVK_PageDown, "⇟"), (kVK_LeftArrow, "←"), (kVK_RightArrow, "→"),
            (kVK_UpArrow, "↑"), (kVK_DownArrow, "↓"), (kVK_ANSI_KeypadClear, "⌧"),
            (kVK_ANSI_KeypadEnter, "⌤"),
        ])
    func fixedSymbols(keyCode: Int, symbol: String) {
        // A layout that answers "x" for every key must not be asked about these.
        let everythingIsX = KeyNames(character: { _ in "x" }, space: { "Space" })

        #expect(everythingIsX.string(for: Self.binding(keyCode, [.control])) == "⌃" + symbol)
    }

    @Test("F1 to F20 are named F1 to F20")
    func functionKeys() {
        let codes = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19,
            kVK_F20,
        ]
        let shown = codes.map { Self.names().string(for: Self.binding($0, [.command])) }

        #expect(shown == (1...20).map { "⌘F\($0)" })
    }

    @Test("the space bar is named in the language of the app")
    func spaceBar() {
        #expect(
            Self.names(space: "Space").string(for: Self.binding(kVK_Space, [.control])) == "⌃Space")
        #expect(Self.names(space: "空格").string(for: Self.binding(kVK_Space, [.control])) == "⌃空格")
    }

    @Test("a key the layout has no usable name for is shown with its key code")
    func unnamedKey() {
        #expect(Self.names().string(for: Self.binding(200, [.command])) == "⌘Key 200")
        // Nothing, a control character and a blank are not names.
        for unusable in ["", "\r", "\u{1B}", " ", "\u{A0}"] {
            #expect(
                Self.names([200: unusable]).string(for: Self.binding(200, [.command]))
                    == "⌘Key 200")
        }
    }

    @Test("the real layout names the letter and digit keys instead of falling back to a code")
    func liveLayoutAnswers() {
        // Only reads the keyboard layout, which is not the user's data. The names depend on the
        // layout of the machine, so this only checks that there is a name.
        let live = KeyNames.live

        for keyCode in [kVK_ANSI_D, kVK_ANSI_A, kVK_ANSI_1] {
            let name = live.name(of: UInt32(keyCode))
            #expect(!name.isEmpty)
            #expect(!name.hasPrefix("Key"))
        }
        // The word for the space bar exists in the catalog, in whatever language the test runs.
        #expect(live.name(of: UInt32(kVK_Space)) != "settings.key.space")
    }
}
