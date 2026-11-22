import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// Stand-ins for the hot key, the system shortcut list and the preferences. Everything the state
/// does to them is written to `events`, in order. The closures keep the object alive on purpose:
/// a test may not look at it again after it has set it up.
@MainActor
private final class Fake {
    var events: [String] = []
    var systemShortcuts: [HotKeyBinding] = []
    /// Combinations macOS refuses to register.
    var refused: Set<HotKeyBinding> = []

    /// The state as the app makes it. `registered: false` is a shortcut macOS refused at launch.
    func makeSettings(
        binding: HotKeyBinding? = .fullScreen, registered: Bool = true
    ) -> ShortcutSettings {
        let settings = ShortcutSettings(
            binding: binding,
            register: { [self] binding in
                events.append("register(\(binding.displayString))")
                if refused.contains(binding) { throw HotKey.Failure.registrationFailed(-9878) }
            },
            unregister: { [self] in events.append("unregister") },
            systemShortcuts: { [self] in systemShortcuts },
            save: { [self] binding in
                events.append("save(\(binding?.displayString ?? "nil"))")
            })
        if !registered { settings.registrationFailedAtLaunch() }
        return settings
    }
}

@MainActor
@Suite("ShortcutSettings")
struct ShortcutSettingsTests {
    private let current = HotKeyBinding.fullScreen
    private let other = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_G), modifiers: [.command, .shift])

    // MARK: - Starting

    @Test("starts with the saved shortcut in effect, and not recording")
    func startsInEffect() {
        let settings = Fake().makeSettings()

        #expect(settings.binding == current)
        #expect(!settings.notInEffect)
        #expect(!settings.isRecording)
        #expect(settings.notice == nil)
    }

    @Test("a saved shortcut that macOS refused at launch is not in effect")
    func refusedAtLaunch() {
        let settings = Fake().makeSettings()

        settings.registrationFailedAtLaunch()

        #expect(settings.notInEffect)
        #expect(settings.binding == current)
    }

    @Test("with no shortcut there is nothing that could be out of effect")
    func refusedAtLaunchWithNoShortcut() {
        let settings = Fake().makeSettings(binding: nil)

        settings.registrationFailedAtLaunch()

        #expect(settings.binding == nil)
        #expect(!settings.notInEffect)
    }

    // MARK: - Recording

    @Test("recording pauses the hot key, so the combination in use can be pressed again")
    func recordingPausesTheHotKey() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.beginRecording()

        #expect(settings.isRecording)
        #expect(fake.events == ["unregister"])
    }

    @Test("beginning to record twice pauses once")
    func beginningTwice() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.beginRecording()
        settings.beginRecording()

        #expect(fake.events == ["unregister"])
    }

    @Test("a key press that arrives when nothing is recording changes nothing")
    func inputWhileIdle() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.handle(.accept(other))
        settings.handle(.clear)
        settings.handle(.cancel)
        settings.cancelRecording()

        #expect(settings.binding == current)
        #expect(fake.events.isEmpty)
    }

    @Test("a new combination is registered, saved and shown")
    func acceptsANewShortcut() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == other)
        #expect(!settings.isRecording)
        #expect(!settings.notInEffect)
        #expect(settings.notice == nil)
        #expect(fake.events == ["unregister", "register(⇧⌘G)", "save(⇧⌘G)"])
    }

    @Test("the same combination is registered again, with no check and no notice")
    func sameCombination() {
        let fake = Fake()
        // The default may be one macOS uses itself; it was reported at launch, and the user
        // recording it again is not told off a second time.
        fake.systemShortcuts = [current]
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.accept(current))

        #expect(settings.binding == current)
        #expect(settings.notice == nil)
        #expect(fake.events == ["unregister", "register(⌃⌥D)"])
    }

    @Test("a macOS system shortcut is rejected, and the shortcut that was working works again")
    func rejectsASystemShortcut() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == current)
        #expect(!settings.isRecording)
        #expect(settings.notice == .system(other))
        #expect(fake.events == ["unregister", "register(⌃⌥D)"])
    }

    @Test("rejecting a system shortcut with no shortcut set leaves it unset")
    func rejectsASystemShortcutWhenUnset() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings(binding: nil)
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == nil)
        #expect(settings.notice == .system(other))
        #expect(fake.events == ["unregister"])
    }

    @Test("a combination macOS refuses is not saved, and the shortcut that was working is back")
    func rejectsARefusedShortcut() {
        let fake = Fake()
        fake.refused = [other]
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == current)
        #expect(!settings.notInEffect)
        #expect(settings.notice == .refused(other))
        #expect(fake.events == ["unregister", "register(⇧⌘G)", "register(⌃⌥D)"])
    }

    @Test("a refused combination with no shortcut set leaves it unset")
    func rejectsARefusedShortcutWhenUnset() {
        let fake = Fake()
        fake.refused = [other]
        let settings = fake.makeSettings(binding: nil)
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == nil)
        #expect(settings.notice == .refused(other))
        #expect(fake.events == ["unregister", "register(⇧⌘G)"])
    }

    @Test("a refused combination while the saved one is not in effect leaves it not in effect")
    func refusedWhileNotInEffect() {
        let fake = Fake()
        fake.refused = [other]
        let settings = fake.makeSettings(binding: current, registered: false)
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == current)
        #expect(settings.notInEffect)
        #expect(settings.notice == .refused(other))
        // The saved one was not registered before, so it is not registered now.
        #expect(fake.events == ["unregister", "register(⇧⌘G)"])
    }

    @Test("a combination that works while the saved one is not in effect ends the warning")
    func successWhileNotInEffect() {
        let fake = Fake()
        let settings = fake.makeSettings(binding: current, registered: false)
        settings.beginRecording()

        settings.handle(.accept(other))

        #expect(settings.binding == other)
        #expect(!settings.notInEffect)
    }

    @Test("a key without a modifier is explained, and recording goes on")
    func needsAModifier() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.needsModifier)

        #expect(settings.isRecording)
        #expect(settings.notice == .needsModifier)
        #expect(fake.events == ["unregister"])
    }

    @Test("a later try replaces the explanation, and a successful one removes it")
    func noticeLastsUntilTheNextTry() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording()
        settings.handle(.accept(other))
        #expect(settings.notice == .system(other))

        settings.beginRecording()
        #expect(settings.notice == nil)
        settings.handle(.needsModifier)
        #expect(settings.notice == .needsModifier)
        settings.handle(.accept(HotKeyBinding(keyCode: 0, modifiers: [.command])))
        #expect(settings.notice == nil)
    }

    @Test("leaving the page removes the notice")
    func leavingThePage() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording()
        settings.handle(.accept(other))

        settings.clearNotice()

        #expect(settings.notice == nil)
    }

    // MARK: - Leaving without a new shortcut

    @Test("Esc ends recording and the shortcut that was working works again")
    func cancel() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.cancel)

        #expect(!settings.isRecording)
        #expect(settings.binding == current)
        #expect(fake.events == ["unregister", "register(⌃⌥D)"])
    }

    @Test("every other way out of recording cancels it the same way")
    func cancelRecordingDirectly() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()
        settings.handle(.needsModifier)

        settings.cancelRecording()

        #expect(!settings.isRecording)
        // The explanation belonged to the try that was given up.
        #expect(settings.notice == nil)
        #expect(fake.events == ["unregister", "register(⌃⌥D)"])
    }

    @Test("cancelling with no shortcut set, or one that was not in effect, registers nothing")
    func cancelRegistersNothingWhenThereWasNothingInEffect() {
        let unsetFake = Fake()
        let unset = unsetFake.makeSettings(binding: nil)
        unset.beginRecording()
        unset.cancelRecording()
        #expect(unsetFake.events == ["unregister"])

        let idleFake = Fake()
        let notInEffect = idleFake.makeSettings(binding: current, registered: false)
        notInEffect.beginRecording()
        notInEffect.cancelRecording()
        #expect(idleFake.events == ["unregister"])
        #expect(notInEffect.notInEffect)
    }

    @Test("if the shortcut cannot be put back after a cancel, it is shown as not in effect")
    func cancelCannotRestore() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()
        fake.refused = [current]

        settings.cancelRecording()

        #expect(settings.binding == current)
        #expect(settings.notInEffect)
    }

    @Test("Delete removes the shortcut: nothing registered, and it is saved as not set")
    func clear() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording()

        settings.handle(.clear)

        #expect(settings.binding == nil)
        #expect(!settings.isRecording)
        #expect(!settings.notInEffect)
        #expect(fake.events == ["unregister", "save(nil)"])
    }

    @Test("clearing a shortcut that was not in effect ends the warning")
    func clearWhileNotInEffect() {
        let settings = Fake().makeSettings(binding: current, registered: false)
        settings.beginRecording()

        settings.handle(.clear)

        #expect(!settings.notInEffect)
    }

    // MARK: - Restore default

    @Test("Restore Default goes through the same checks as a recorded shortcut")
    func resetToDefault() {
        let fake = Fake()
        let settings = fake.makeSettings(binding: other)
        #expect(settings.canReset)

        settings.resetToDefault()

        #expect(settings.binding == .fullScreen)
        #expect(fake.events == ["register(⌃⌥D)", "save(⌃⌥D)"])
    }

    @Test("Restore Default does not change a shortcut that it cannot register")
    func resetIsRefused() {
        let fake = Fake()
        fake.refused = [.fullScreen]
        let settings = fake.makeSettings(binding: other)

        settings.resetToDefault()

        #expect(settings.binding == other)
        #expect(settings.notice == .refused(.fullScreen))
        // The shortcut in use is put back, in case the failed try took it away.
        #expect(fake.events == ["register(⌃⌥D)", "register(⇧⌘G)"])
    }

    @Test("Restore Default is for when the shortcut is something else, or not set")
    func canReset() {
        #expect(!Fake().makeSettings(binding: .fullScreen).canReset)
        #expect(Fake().makeSettings(binding: other).canReset)
        #expect(Fake().makeSettings(binding: nil).canReset)
    }

    // MARK: - Try again

    @Test("trying again registers the saved shortcut, and the warning goes when it works")
    func retryWorks() {
        let fake = Fake()
        let settings = fake.makeSettings(binding: current, registered: false)

        settings.retry()

        #expect(!settings.notInEffect)
        #expect(fake.events == ["register(⌃⌥D)"])
    }

    @Test("the warning stays when trying again fails")
    func retryFails() {
        let fake = Fake()
        fake.refused = [current]
        let settings = fake.makeSettings(binding: current, registered: false)

        settings.retry()

        #expect(settings.notInEffect)
        #expect(settings.binding == current)
    }

    @Test("trying again does nothing when the shortcut is in effect, or not set")
    func retryHasNothingToDo() {
        let fake = Fake()
        fake.makeSettings().retry()
        fake.makeSettings(binding: nil).retry()

        #expect(fake.events.isEmpty)
    }

    @Test("trying again does nothing while recording: the hot key stays paused")
    func retryWhileRecording() {
        let fake = Fake()
        let settings = fake.makeSettings(binding: current, registered: false)
        settings.beginRecording()

        settings.retry()

        // Registering now would give the hot key back to the user who is pressing keys to record,
        // and pressing the combination in use would take a screenshot.
        #expect(fake.events == ["unregister"])
        #expect(settings.isRecording)
        #expect(settings.notInEffect)
    }
}
