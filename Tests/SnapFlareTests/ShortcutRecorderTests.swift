import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import SnapFlare

/// Stand-ins for the hot key and the preferences. No real hot key is registered, no preference is
/// written, and every event is made by hand and never sent anywhere.
///
/// The closures hold the fake with a strong reference: Swift may release an object after its last
/// use, and an unowned one would be gone by the time the closure runs.
@MainActor
private final class Fake {
    var registered: [HotKeyBinding] = []
    var unregistered = 0
    var saved: [HotKeyBinding?] = []

    /// Settings with the full-screen action only: the other two are not set, so what happens to
    /// them cannot get into the way of what these tests are about.
    func makeSettings(binding: HotKeyBinding? = .fullScreen) -> ShortcutSettings {
        ShortcutSettings(
            bindings: binding.map { [.fullScreen: $0] } ?? [:],
            register: { [self] _, binding in registered.append(binding) },
            unregister: { [self] _ in unregistered += 1 },
            systemShortcuts: { [] },
            save: { [self] _, binding in saved.append(binding) })
    }
}

/// A recorder that is recording, as far as the logic goes: the settings, the coordinator that
/// reads the keys, and the control it is about. No window.
@MainActor
private struct Recorder {
    let fake = Fake()
    let settings: ShortcutSettings
    let coordinator: ShortcutRecorderView.Coordinator
    let field = RecorderField()

    init(binding: HotKeyBinding? = .fullScreen) {
        settings = fake.makeSettings(binding: binding)
        coordinator = ShortcutRecorderView.Coordinator(settings: settings, kind: .fullScreen)
        field.frame = NSRect(origin: .zero, size: RecorderField.size)
        coordinator.field = field
        settings.beginRecording(.fullScreen)
    }

    func key(_ keyCode: Int, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: UInt16(keyCode)))
    }

    func click(at point: NSPoint) throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
}

@MainActor
@Suite("Shortcut recorder")
struct ShortcutRecorderTests {
    /// A layout in which only D is known; the rest has no name.
    private static let names = KeyNames(
        character: { $0 == UInt32(kVK_ANSI_D) ? "d" : nil }, space: { "Space" })
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")

    // MARK: - What the control shows

    @Test("a function key with no modifier is written as its own name (ADR-038)")
    func lookOfAFunctionKey() {
        let look = RecorderLook(
            kind: .fullScreen, binding: HotKeyBinding(keyCode: UInt32(kVK_F1), modifiers: []),
            isRecording: false, names: Self.names, locale: Self.english)

        // The name of a function key does not come from the layout.
        #expect(look.text == "F1")
        #expect(!look.isPlaceholder)
        #expect(look.accessibilityValue == "F1")
    }

    @Test("a saved shortcut is written as the layout names it, in the primary color")
    func lookOfAShortcut() {
        let look = RecorderLook(
            kind: .fullScreen, binding: .fullScreen, isRecording: false, names: Self.names,
            locale: Self.english)

        #expect(look.text == "⌃⌥D")
        #expect(!look.isPlaceholder)
        #expect(!look.isRecording)
        #expect(look.accessibilityLabel == "Full-screen capture shortcut")
        #expect(look.accessibilityValue == "⌃⌥D")
    }

    @Test("no shortcut reads 'Not set', in the secondary color")
    func lookOfNoShortcut() {
        let look = RecorderLook(
            kind: .fullScreen, binding: nil, isRecording: false, names: Self.names,
            locale: Self.english)

        #expect(look.text == "Not set")
        #expect(look.isPlaceholder)
        #expect(!look.isRecording)
        #expect(look.accessibilityValue == "Not set")
    }

    @Test("recording shows the prompt, whatever the shortcut is")
    func lookWhileRecording() {
        for binding in [HotKeyBinding.fullScreen, nil] {
            let look = RecorderLook(
                kind: .fullScreen, binding: binding, isRecording: true, names: Self.names,
                locale: Self.english)

            #expect(look.text == "Press a shortcut")
            #expect(look.isPlaceholder)
            #expect(look.isRecording)
        }
    }

    @Test("holding modifiers while recording shows their caps live, before a key is pressed")
    func lookWhileHoldingModifiers() {
        let look = RecorderLook(
            kind: .fullScreen, binding: .fullScreen, isRecording: true,
            recordingModifiers: [.command, .shift], names: Self.names, locale: Self.english)
        #expect(look.isRecording)
        #expect(look.isPlaceholder)
        #expect(look.caps == ["⇧", "⌘"])
        #expect(look.prompt == nil)
        #expect(look.text == "⇧⌘")
    }

    @Test("the live modifier caps follow the macOS order ⌃⌥⇧⌘")
    func modifierCapsInOrder() {
        #expect(
            RecorderLook.modifierCaps([.command, .control, .shift, .option]) == [
                "⌃", "⌥", "⇧", "⌘",
            ])
        #expect(RecorderLook.modifierCaps([]) == [])
    }

    @Test("a modifier press while recording is shown live and goes on, not swallowed")
    func flagsChangedShowsModifiers() throws {
        let recorder = Recorder()
        let event = try #require(
            NSEvent.keyEvent(
                with: .flagsChanged, location: .zero, modifierFlags: [.command, .shift],
                timestamp: 0, windowNumber: 0, context: nil, characters: "",
                charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(kVK_Shift)))
        let taken = recorder.coordinator.take(event)
        #expect(taken == false)
        #expect(recorder.settings.recordingModifiers == [.command, .shift])
    }

    @Test("the control speaks Simplified Chinese when asked to")
    func lookInChinese() {
        let unset = RecorderLook(
            kind: .fullScreen, binding: nil, isRecording: false, names: Self.names,
            locale: Self.chinese)
        let recording = RecorderLook(
            kind: .fullScreen, binding: nil, isRecording: true, names: Self.names,
            locale: Self.chinese)

        #expect(unset.text == "未设置")
        #expect(recording.text == "请按快捷键")
        #expect(unset.accessibilityLabel == "全屏截图快捷键")
    }

    @Test("each control is named after its own action, for VoiceOver")
    func accessibilityLabelFollowsTheAction() {
        func label(_ kind: HotKeyAction, _ locale: Locale) -> String {
            RecorderLook(
                kind: kind, binding: nil, isRecording: false, names: Self.names, locale: locale
            ).accessibilityLabel
        }

        #expect(label(.region, Self.english) == "Capture shortcut")
        #expect(label(.window, Self.english) == "Window capture shortcut")
        #expect(label(.fullScreen, Self.english) == "Full-screen capture shortcut")
        #expect(label(.recents, Self.english) == "Recent screenshots shortcut")
        #expect(label(.region, Self.chinese) == "截图快捷键")
        #expect(label(.window, Self.chinese) == "窗口截图快捷键")
        #expect(label(.fullScreen, Self.chinese) == "全屏截图快捷键")
        #expect(label(.recents, Self.chinese) == "最近截图快捷键")
    }

    // MARK: - The control

    @Test("the control has a fixed size, so that its text changing moves nothing")
    func fieldSize() {
        let field = RecorderField()

        #expect(field.intrinsicContentSize == RecorderField.size)
        #expect(RecorderField.size == NSSize(width: 140, height: 28))
    }

    @Test("VoiceOver gets the label and the value of the look, and a button role")
    func fieldAccessibility() {
        let field = RecorderField()

        field.look = RecorderLook(
            kind: .fullScreen, binding: .fullScreen, isRecording: false, names: Self.names,
            locale: Self.english)

        #expect(field.accessibilityLabel() == "Full-screen capture shortcut")
        #expect(field.accessibilityValue() as? String == "⌃⌥D")
        #expect(field.accessibilityRole() == .button)
        #expect(field.isAccessibilityElement())
    }

    @Test("clicking the control, and pressing it from VoiceOver, ask to start recording")
    func fieldPress() throws {
        let recorder = Recorder()
        var presses = 0
        recorder.field.onPress = { presses += 1 }

        recorder.field.mouseDown(with: try recorder.click(at: NSPoint(x: 10, y: 10)))
        #expect(presses == 1)

        #expect(recorder.field.accessibilityPerformPress())
        #expect(presses == 2)
    }

    @Test("a click that only brings the window to the front still reaches the control")
    func fieldAcceptsFirstMouse() {
        #expect(RecorderField().acceptsFirstMouse(for: nil))
    }

    // MARK: - The keys

    @Test("a key press is taken, and recorded as the new shortcut")
    func aKeyIsTaken() throws {
        let recorder = Recorder()
        let new = HotKeyBinding(keyCode: UInt32(kVK_ANSI_K), modifiers: [.control, .option])

        let taken = recorder.coordinator.take(try recorder.key(kVK_ANSI_K, [.control, .option]))

        #expect(taken)
        #expect(recorder.settings.binding(for: .fullScreen) == new)
        #expect(!recorder.settings.isRecording)
        #expect(recorder.fake.saved == [new])
    }

    @Test(
        "⌘W, ⌘Q and ⌘, are shortcuts to record, not commands for the window and the menu",
        arguments: [kVK_ANSI_W, kVK_ANSI_Q, kVK_ANSI_Comma])
    func windowShortcutsAreRecorded(keyCode: Int) throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.key(keyCode, [.command]))

        // Taken means it goes no further: the window does not close, the app does not quit.
        #expect(taken)
        #expect(
            recorder.settings.binding(for: .fullScreen)
                == HotKeyBinding(keyCode: UInt32(keyCode), modifiers: [.command]))
    }

    @Test("Esc is taken and stops recording with the shortcut as it was")
    func escape() throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.key(kVK_Escape))

        #expect(taken)
        #expect(!recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == .fullScreen)
        // The hot key was paused for recording, and is back.
        #expect(recorder.fake.registered == [.fullScreen])
        #expect(recorder.fake.saved.isEmpty)
    }

    @Test("Delete is taken and removes the shortcut")
    func delete() throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.key(kVK_Delete))

        #expect(taken)
        #expect(recorder.settings.binding(for: .fullScreen) == nil)
        #expect(recorder.fake.saved.count == 1)
        #expect(recorder.fake.saved.map { $0 == nil } == [true])
    }

    @Test("a key that is no shortcut on its own is taken, says so, and recording goes on")
    func notAShortcut() throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.key(kVK_ANSI_D))

        #expect(taken)
        #expect(recorder.settings.notice == .notAShortcut)
        #expect(recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == .fullScreen)
    }

    @Test("a function key with no modifier is recorded as a shortcut (ADR-038)")
    func functionKeyWithNoModifier() throws {
        let recorder = Recorder()
        let f1 = HotKeyBinding(keyCode: UInt32(kVK_F1), modifiers: [])

        // What the probe of 2026-12-09 measured on a real keyboard with "Use F1, F2, etc. keys as
        // standard function keys" on: a key down, the function flag set, none of the four
        // modifiers.
        let taken = recorder.coordinator.take(
            try recorder.key(kVK_F1, NSEvent.ModifierFlags(rawValue: 0x8001_00)))

        #expect(taken)
        #expect(recorder.settings.notice == nil)
        #expect(!recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == f1)
        #expect(recorder.fake.registered.last == f1)
        #expect(recorder.fake.saved.last == .some(f1))
    }

    // MARK: - The clicks

    @Test("a click on the control goes on to the control, and recording goes on")
    func clickOnTheControl() throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.click(at: NSPoint(x: 75, y: 12)))

        #expect(!taken)
        #expect(recorder.settings.isRecording)
    }

    @Test("a click anywhere else goes on to what was clicked, and recording stops")
    func clickElsewhere() throws {
        let recorder = Recorder()

        let taken = recorder.coordinator.take(try recorder.click(at: NSPoint(x: 400, y: 200)))

        #expect(!taken)
        #expect(!recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == .fullScreen)
        #expect(recorder.fake.registered == [.fullScreen])
    }

    // MARK: - Listening

    @Test("the coordinator listens while the control records, and not otherwise")
    func listeningFollowsRecording() {
        let recorder = Recorder()
        #expect(!recorder.coordinator.isListening)

        recorder.coordinator.recordingChanged(to: true)
        recorder.coordinator.recordingChanged(to: true)
        #expect(recorder.coordinator.isListening)

        recorder.coordinator.recordingChanged(to: false)
        #expect(!recorder.coordinator.isListening)
    }

    @Test("the app going to the background stops recording")
    func leavingTheApp() {
        let recorder = Recorder()
        recorder.coordinator.recordingChanged(to: true)

        NotificationCenter.default.post(
            name: NSApplication.didResignActiveNotification, object: nil)

        #expect(!recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == .fullScreen)
        // The hot key was paused for recording, and is back.
        #expect(recorder.fake.registered == [.fullScreen])
        recorder.coordinator.recordingChanged(to: false)
    }

    @Test("the window closing stops recording with the shortcut as it was")
    func closingTheWindow() {
        let recorder = Recorder()
        recorder.coordinator.recordingChanged(to: true)

        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: nil)

        #expect(!recorder.settings.isRecording)
        #expect(recorder.settings.binding(for: .fullScreen) == .fullScreen)
        // The hot key was paused for recording, and is back.
        #expect(recorder.fake.registered == [.fullScreen])
        recorder.coordinator.recordingChanged(to: false)
    }

    @Test("taking the control down stops listening, and recording is cancelled right after")
    func dismantling() async {
        let recorder = Recorder()
        recorder.coordinator.recordingChanged(to: true)

        ShortcutRecorderView.dismantleNSView(recorder.field, coordinator: recorder.coordinator)

        #expect(!recorder.coordinator.isListening)
        await Task.yield()
        #expect(!recorder.settings.isRecording)
        // The hot key was paused for recording, and is back.
        #expect(recorder.fake.registered == [.fullScreen])
    }

    @Test("taking down the control of one action does not end the recording of another")
    func dismantlingAnotherRow() async {
        let recorder = Recorder()
        let region = ShortcutRecorderView.Coordinator(settings: recorder.settings, kind: .region)

        ShortcutRecorderView.dismantleNSView(RecorderField(), coordinator: region)
        await Task.yield()

        #expect(recorder.settings.recording == .fullScreen)
    }

    @Test("the control that is taken down while its own action records ends that recording")
    func dismantlingTheRecordingRow() async {
        let recorder = Recorder()

        ShortcutRecorderView.dismantleNSView(recorder.field, coordinator: recorder.coordinator)
        await Task.yield()

        #expect(recorder.settings.recording == nil)
    }

    @Test("a page that is taken down while it records does not change the settings in the middle")
    func takingDownARecordingPage() async {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)

        // The hosting view goes at the end of the pool. Changing the settings while it does used
        // to crash: the views observe them, and SwiftUI is taking those views down.
        autoreleasepool {
            let host = NSHostingView(rootView: ShortcutsPage(settings: settings))
            _ = host.fittingSize
        }

        await Task.yield()
        #expect(!settings.isRecording)
        // The hot key was paused for recording, and is back.
        #expect(fake.registered == [.fullScreen])
    }

    @Test("once recording has ended, the app going to the background does not touch the settings")
    func notListeningAnyMore() {
        let recorder = Recorder()
        recorder.coordinator.recordingChanged(to: true)
        recorder.coordinator.recordingChanged(to: false)
        // A second recording, which this coordinator does not listen for.
        recorder.settings.cancelRecording()
        recorder.settings.beginRecording(.fullScreen)

        NotificationCenter.default.post(
            name: NSApplication.didResignActiveNotification, object: nil)

        #expect(recorder.settings.isRecording)
    }
}
