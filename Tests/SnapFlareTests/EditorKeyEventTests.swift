import AppKit
import Testing

@testable import SnapFlare

/// The key events of AppKit as the editor reads them, made by hand: no window, no keyboard.
@Suite("EditorKeyEvent")
struct EditorKeyEventTests {
    /// - Parameters:
    ///   - characters: What the key has with no modifier but Shift.
    ///   - typed: What the key types with the modifiers, when that is not the same.
    private func key(
        _ characters: String, typed: String? = nil, code: UInt16,
        _ flags: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: typed ?? characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code)!
    }

    private func action(_ event: NSEvent) -> EditorAction? {
        EditorKeyMap.action(for: EditorKeyEvent(event))
    }

    @Test("the key code, the character and the modifiers of the event")
    func fields() {
        let event = EditorKeyEvent(key("z", code: 6, [.command]))
        #expect(event == EditorKeyEvent(keyCode: 6, characters: "z", modifiers: [.command]))

        let all = EditorKeyEvent(key("z", code: 6, [.command, .shift, .option, .control]))
        #expect(all.modifiers == [.command, .shift, .option, .control])
    }

    @Test("the character is the one the key has without the modifiers, not the one it types")
    func charactersIgnoreModifiers() {
        // ⌃Z types a control character and ⌥Z a symbol, but the key is Z all the same.
        let control = EditorKeyEvent(key("z", typed: "\u{1A}", code: 6, [.control]))
        #expect(control.characters == "z")
        let option = EditorKeyEvent(key("z", typed: "Ω", code: 6, [.option]))
        #expect(option.characters == "z")
    }

    @Test("⇧⌘Z is a redo, whichever case the character comes in")
    func redo() {
        #expect(action(key("Z", code: 6, [.command, .shift])) == .redo)
        #expect(action(key("z", code: 6, [.command, .shift])) == .redo)
    }

    @Test("⌘+ is a zoom in, and so is ⌘=")
    func zoomIn() {
        #expect(action(key("+", code: 24, [.command, .shift])) == .zoomIn)
        #expect(action(key("=", code: 24, [.command])) == .zoomIn)
    }

    @Test("Caps Lock is not a modifier of a shortcut")
    func capsLock() {
        #expect(action(key("c", code: 8, [.command, .capsLock])) == .copy)
    }

    @Test("the forward delete key, which carries the function flag, deletes the selection")
    func forwardDelete() {
        #expect(action(key("\u{F728}", code: 117, [.function])) == .deleteSelection)
        #expect(action(key("\u{7F}", code: 51)) == .deleteSelection)
        #expect(action(key("\u{1B}", code: 53)) == .escape)
    }

    @Test("a combination with another modifier is not a shortcut")
    func otherModifiers() {
        #expect(action(key("z", code: 6, [.command, .option])) == nil)
        #expect(action(key("z", code: 6, [.command, .control])) == nil)
        #expect(action(key("z", code: 6, [.control])) == nil)
        #expect(action(key("\u{1B}", code: 53, [.shift])) == nil)
    }

    @Test("the modifiers the hardware adds on a Mac keyboard are left out")
    func deviceBits() {
        // The left Command key sets a device-dependent bit besides the flag itself.
        let flags = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.command.rawValue | 0x08)
        #expect(action(key("s", code: 1, flags)) == .save)
    }
}
