import AppKit
import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// The events are made by hand and never sent anywhere: no window, no real key press.
@Suite("RecorderInput")
struct RecorderInputTests {
    private static func input(_ keyCode: Int, _ modifiers: HotKeyBinding.Modifiers = [])
        -> RecorderInput
    {
        RecorderInput(keyCode: UInt32(keyCode), modifiers: modifiers)
    }

    private static func binding(_ keyCode: Int, _ modifiers: HotKeyBinding.Modifiers)
        -> HotKeyBinding
    {
        HotKeyBinding(keyCode: UInt32(keyCode), modifiers: modifiers)
    }

    private static func event(
        _ type: NSEvent.EventType = .keyDown, keyCode: Int, flags: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                keyCode: UInt16(keyCode)))
    }

    // MARK: - The rules

    @Test("Esc with no modifier cancels, and Delete with no modifier clears")
    func escapeAndDelete() {
        #expect(Self.input(kVK_Escape) == .cancel)
        #expect(Self.input(kVK_Delete) == .clear)
    }

    @Test("Esc and Delete with a modifier are ordinary keys")
    func escapeAndDeleteWithModifiers() {
        #expect(
            Self.input(kVK_Escape, [.command]) == .accept(Self.binding(kVK_Escape, [.command])))
        #expect(
            Self.input(kVK_Delete, [.control, .option])
                == .accept(Self.binding(kVK_Delete, [.control, .option])))
        // With shift alone they are keys that are no shortcut on their own, not a cancel or a
        // clear.
        #expect(Self.input(kVK_Escape, [.shift]) == .notAShortcut)
        #expect(Self.input(kVK_Delete, [.shift]) == .notAShortcut)
    }

    @Test("a key that types something needs a modifier, and shift alone is not one")
    func keysThatAreNoShortcut() {
        #expect(Self.input(kVK_ANSI_D) == .notAShortcut)
        #expect(Self.input(kVK_ANSI_D, [.shift]) == .notAShortcut)
        // Forward delete is not Delete: it does not clear.
        #expect(Self.input(kVK_ForwardDelete) == .notAShortcut)
        // Neither are the other keys with no character of their own (F-009, ADR-038).
        for key in [kVK_LeftArrow, kVK_Tab, kVK_Return, kVK_Space, kVK_Home] {
            #expect(Self.input(key) == .notAShortcut)
            #expect(Self.input(key, [.shift]) == .notAShortcut)
        }
    }

    @Test(
        "a function key is a shortcut on its own",
        arguments: [kVK_F1, kVK_F3, kVK_F12, kVK_F13, kVK_F20])
    func functionKeyAlone(keyCode: Int) {
        #expect(Self.input(keyCode) == .accept(Self.binding(keyCode, [])))
        #expect(Self.input(keyCode, [.shift]) == .accept(Self.binding(keyCode, [.shift])))
    }

    @Test(
        "command, control or option makes a shortcut, with or without the other modifiers",
        arguments: [
            HotKeyBinding.Modifiers([.command]), [.control], [.option], [.shift, .command],
            [.control, .option], [.control, .option, .shift, .command],
        ])
    func acceptsAShortcut(modifiers: HotKeyBinding.Modifiers) {
        #expect(
            Self.input(kVK_ANSI_D, modifiers) == .accept(Self.binding(kVK_ANSI_D, modifiers)))
    }

    // MARK: - From an event

    @Test("a key press is read from the key code and the modifier flags of the event")
    func keyDownEvent() throws {
        let event = try Self.event(keyCode: kVK_ANSI_D, flags: [.control, .option])

        #expect(RecorderInput(event: event) == .accept(.fullScreen))
    }

    @Test("Esc, Delete and a plain key mean the same from an event as from the rules")
    func rulesFromEvents() throws {
        #expect(RecorderInput(event: try Self.event(keyCode: kVK_Escape)) == .cancel)
        #expect(RecorderInput(event: try Self.event(keyCode: kVK_Delete)) == .clear)
        #expect(RecorderInput(event: try Self.event(keyCode: kVK_ANSI_D)) == .notAShortcut)
        #expect(
            RecorderInput(event: try Self.event(keyCode: kVK_F3))
                == .accept(Self.binding(kVK_F3, [])))
    }

    @Test("a function key arrives with the function flag set and no modifier of its own")
    func functionKeyFromARealKeyboard() throws {
        // What the probe of 2026-12-09 measured on a real keyboard with "Use F1, F2, etc. keys as
        // standard function keys" on: keyDown, key code 122, flags 0x800100, characters U+F704.
        // The function flag and the device bits are not modifiers of a shortcut.
        let event = try Self.event(
            keyCode: kVK_F1, flags: NSEvent.ModifierFlags(rawValue: 0x8001_00))

        #expect(RecorderInput(event: event) == .accept(Self.binding(kVK_F1, [])))
    }

    @Test("caps lock, function and keypad flags are not modifiers of a shortcut")
    func otherFlagsAreIgnored() throws {
        // An arrow key arrives with the function and keypad flags set, and may arrive with caps
        // lock on.
        let arrow = try Self.event(
            keyCode: kVK_LeftArrow, flags: [.command, .function, .numericPad, .capsLock])
        #expect(
            RecorderInput(event: arrow) == .accept(Self.binding(kVK_LeftArrow, [.command])))

        let escape = try Self.event(keyCode: kVK_Escape, flags: [.capsLock])
        #expect(RecorderInput(event: escape) == .cancel)
    }

    @Test("a modifier key pressed alone, and a key released, mean nothing")
    func eventsThatMeanNothing() throws {
        let modifier = try Self.event(.flagsChanged, keyCode: kVK_Command, flags: [.command])
        #expect(RecorderInput(event: modifier) == nil)

        let release = try Self.event(.keyUp, keyCode: kVK_ANSI_D, flags: [.command])
        #expect(RecorderInput(event: release) == nil)
    }

    @Test("the modifier flags convert to the four modifiers and nothing else")
    func modifiersFromFlags() {
        #expect(
            HotKeyBinding.Modifiers([.control, .option, .shift, .command, .capsLock, .function])
                == [.control, .option, .shift, .command])
        #expect(HotKeyBinding.Modifiers([.capsLock, .numericPad]) == [])
    }
}
