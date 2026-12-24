import AppKit
import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// What a menu item is given so the system draws the user's shortcut beside it (F-022). A menu
/// item takes one character: the words "F1" would draw an "F", which is what the product owner saw
/// with F1 as his capture shortcut.
@Suite("MenuBarKeyEquivalent")
struct MenuBarKeyEquivalentTests {
    /// A US layout, enough for these tests; the real one comes from `KeyNames`.
    private static func typed(_ keyCode: UInt32) -> String? {
        let letters: [UInt32: String] = [0x00: "a", 0x02: "d", 0x0F: "r", 0x01: "s"]
        return letters[keyCode]
    }

    private func string(_ keyCode: UInt32, _ modifiers: HotKeyBinding.Modifiers = []) -> String? {
        MenuBarKeyEquivalent.string(
            for: HotKeyBinding(keyCode: keyCode, modifiers: modifiers), typed: Self.typed)
    }

    private func function(_ number: Int) -> String {
        String(Character(UnicodeScalar(UInt32(NSF1FunctionKey + number - 1))!))
    }

    @Test("F1 to F20 are the characters AppKit draws as F1 to F20")
    func functionKeys() throws {
        for (index, keyCode) in HotKeyBinding.functionKeys.enumerated() {
            let key = try #require(string(keyCode))
            #expect(key == function(index + 1), "F\(index + 1)")
            #expect(key.count == 1)
        }
        // The one the product owner uses: F1 with nothing held.
        #expect(string(UInt32(kVK_F1)) == function(1))
    }

    @Test("a letter is that letter, in lower case, as a menu item takes it")
    func letters() {
        #expect(string(0x00, [.control, .option]) == "a")
        #expect(string(0x02, [.control, .option]) == "d")
        #expect(string(0x0F, [.command]) == "r")
    }

    @Test("keys that type nothing are the character AppKit draws for them")
    func specialKeys() {
        #expect(
            string(UInt32(kVK_LeftArrow))
                == String(Character(UnicodeScalar(UInt32(NSLeftArrowFunctionKey))!)))
        #expect(
            string(UInt32(kVK_RightArrow))
                == String(Character(UnicodeScalar(UInt32(NSRightArrowFunctionKey))!)))
        #expect(
            string(UInt32(kVK_UpArrow))
                == String(Character(UnicodeScalar(UInt32(NSUpArrowFunctionKey))!)))
        #expect(
            string(UInt32(kVK_DownArrow))
                == String(Character(UnicodeScalar(UInt32(NSDownArrowFunctionKey))!)))
        #expect(string(UInt32(kVK_Return)) == "\r")
        #expect(string(UInt32(kVK_Tab)) == "\t")
        #expect(string(UInt32(kVK_Space)) == " ")
        #expect(string(UInt32(kVK_Delete)) == "\u{8}")
        #expect(string(UInt32(kVK_Escape)) == "\u{1b}")
    }

    @Test("a key nothing can name gives no character, so the item shows no key")
    func unknownKey() {
        #expect(string(0x7F) == nil)
        #expect(
            MenuBarKeyEquivalent.string(
                for: HotKeyBinding(keyCode: 0x7F, modifiers: [.command]), typed: { _ in nil })
                == nil)
        // A layout that answers more than one character is not a key a menu can show.
        #expect(
            MenuBarKeyEquivalent.string(
                for: HotKeyBinding(keyCode: 0x00, modifiers: [.command]), typed: { _ in "ab" })
                == nil)
    }

    @Test("the character does not depend on the modifiers: they go to the item separately")
    func modifiersAreSeparate() {
        #expect(string(0x00, []) == string(0x00, [.command, .shift]))
        #expect(string(UInt32(kVK_F1), []) == string(UInt32(kVK_F1), [.command]))
    }
}
