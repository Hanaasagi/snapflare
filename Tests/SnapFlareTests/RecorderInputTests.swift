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
        // With shift alone they are keys without a usable modifier, not a cancel or a clear.
        #expect(Self.input(kVK_Escape, [.shift]) == .needsModifier)
        #expect(Self.input(kVK_Delete, [.shift]) == .needsModifier)
    }

    @Test("a key with no modifier, or with shift alone, needs a modifier")
    func needsAModifier() {
        #expect(Self.input(kVK_ANSI_D) == .needsModifier)
        #expect(Self.input(kVK_ANSI_D, [.shift]) == .needsModifier)
        // Forward delete is not Delete: it does not clear.
        #expect(Self.input(kVK_ForwardDelete) == .needsModifier)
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
        #expect(RecorderInput(event: try Self.event(keyCode: kVK_ANSI_D)) == .needsModifier)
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
