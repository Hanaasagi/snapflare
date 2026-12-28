import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// Stand-ins for the hot keys, the system shortcut list and the preferences. Everything the state
/// does to them is written to `events`, in order. The closures keep the object alive on purpose:
/// a test may not look at it again after it has set it up.
///
/// The hot keys behave like the real ones in the one way that matters here: the system does not
/// register a combination twice, so asking for one that another action still holds is refused.
/// `registered` is what is registered now.
@MainActor
private final class Fake {
    typealias Kind = HotKeyAction

    /// A shortcut on the three captures that the tests go over: the defaults of the region and
    /// the full-screen captures, and the one the user set for the window capture, which has no
    /// default (F-012).
    static let defaults: [Kind: HotKeyBinding] = [
        .region: .region, .window: .window, .fullScreen: .fullScreen,
    ]
    /// A shortcut for the scrolling capture, which has no default (F-012): the user set this one.
    static let scrolling = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_F), modifiers: [.control, .option])
    /// Every action with a shortcut, for the tests that go over all of them: the defaults, the
    /// one the user set for the scrolling capture, and the default of the drawer.
    static let everyAction = defaults.merging([.scroll: scrolling, .recents: .recents]) { $1 }

    /// One try to register a combination for an action.
    private struct Attempt: Hashable {
        let kind: Kind
        let binding: HotKeyBinding
    }

    var events: [String] = []
    var systemShortcuts: [HotKeyBinding] = []
    private var refused: Set<Attempt> = []
    private(set) var registered: [Kind: HotKeyBinding] = [:]
    /// What the preferences were told to keep, as the settings left them.
    private(set) var saved: [Kind: HotKeyBinding?] = [:]

    /// Makes macOS refuse to register `binding` for each of `kinds`, and for those only.
    func refuse(_ binding: HotKeyBinding, for kinds: [Kind]) {
        for kind in kinds { refused.insert(Attempt(kind: kind, binding: binding)) }
    }

    /// The state as the app makes it. Every shortcut is taken to be registered, except those in
    /// `notInEffect`: shortcuts macOS refused at launch.
    func makeSettings(
        _ bindings: [Kind: HotKeyBinding] = Fake.defaults, notInEffect: Set<Kind> = []
    ) -> ShortcutSettings {
        for (kind, binding) in bindings where !notInEffect.contains(kind) {
            registered[kind] = binding
        }
        let settings = ShortcutSettings(
            bindings: bindings,
            register: { [self] kind, binding in
                events.append("register(\(kind.rawValue) \(binding.displayString))")
                if refused.contains(Attempt(kind: kind, binding: binding))
                    || registered.contains(where: { $0.key != kind && $0.value == binding })
                {
                    throw HotKey.Failure.registrationFailed(-9878)
                }
                registered[kind] = binding
            },
            unregister: { [self] kind in
                events.append("unregister(\(kind.rawValue))")
                registered[kind] = nil
            },
            systemShortcuts: { [self] in systemShortcuts },
            save: { [self] kind, binding in
                events.append("save(\(kind.rawValue) \(binding?.displayString ?? "nil"))")
                saved[kind] = .some(binding)
            })
        for kind in notInEffect { settings.registrationFailedAtLaunch(kind) }
        return settings
    }
}

@MainActor
@Suite("ShortcutSettings")
struct ShortcutSettingsTests {
    private typealias Kind = HotKeyAction

    private let other = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_G), modifiers: [.command, .shift])
    private let another = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_H), modifiers: [.command, .shift])

    /// What pausing the hot keys for recording does, when all three are registered.
    private let pausing = ["unregister(region)", "unregister(window)", "unregister(fullScreen)"]
    /// What putting all three back as they were does.
    private let restoring = [
        "register(region ⌃⌥A)", "register(window ⌃⌥S)", "register(fullScreen ⌃⌥D)",
    ]

    // MARK: - Starting

    @Test("starts with the saved shortcuts in effect, and not recording")
    func startsInEffect() {
        let settings = Fake().makeSettings()

        #expect(settings.binding(for: .region) == .region)
        #expect(settings.binding(for: .window) == .window)
        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(settings.bindings == Fake.defaults)
        #expect(settings.notInEffect.isEmpty)
        #expect(settings.recording == nil)
        #expect(!settings.isRecording)
        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
    }

    @Test("an action that has no saved shortcut starts unset")
    func startsUnset() {
        let settings = Fake().makeSettings([.region: .region, .fullScreen: .fullScreen])

        #expect(settings.binding(for: .window) == nil)
        #expect(settings.bindings == [.region: .region, .fullScreen: .fullScreen])
    }

    @Test("a shortcut that macOS refused at launch is not in effect, and the others are")
    func refusedAtLaunch() {
        let settings = Fake().makeSettings()

        settings.registrationFailedAtLaunch(.window)

        #expect(settings.isNotInEffect(.window))
        #expect(!settings.isNotInEffect(.region))
        #expect(!settings.isNotInEffect(.fullScreen))
        #expect(settings.binding(for: .window) == .window)
    }

    @Test("with no shortcut there is nothing that could be out of effect")
    func refusedAtLaunchWithNoShortcut() {
        let settings = Fake().makeSettings([.region: .region])

        settings.registrationFailedAtLaunch(.window)

        #expect(settings.binding(for: .window) == nil)
        #expect(!settings.isNotInEffect(.window))
    }

    // MARK: - Recording

    @Test("the live modifier feedback only lives while recording, and clears on every way out")
    func recordingModifiersLifecycle() {
        let fake = Fake()
        let settings = fake.makeSettings()
        // Not recording yet: a modifier report is ignored.
        settings.setRecordingModifiers([.command])
        #expect(settings.recordingModifiers == [])
        settings.beginRecording(.fullScreen)
        settings.setRecordingModifiers([.command, .shift])
        #expect(settings.recordingModifiers == [.command, .shift])
        // Cancelling clears it, and beginning again starts empty.
        settings.cancelRecording()
        #expect(settings.recordingModifiers == [])
        settings.beginRecording(.fullScreen)
        #expect(settings.recordingModifiers == [])
        // Accepting a combination clears it.
        settings.setRecordingModifiers([.option])
        settings.handle(.accept(.fullScreen))
        #expect(settings.recordingModifiers == [])
        // Clearing the binding clears it too.
        settings.beginRecording(.fullScreen)
        settings.setRecordingModifiers([.option])
        settings.handle(.clear)
        #expect(settings.recordingModifiers == [])
    }

    @Test("recording pauses every hot key, so no combination in use can take a screenshot")
    func recordingPausesAllHotKeys() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.beginRecording(.region)

        #expect(settings.isRecording)
        #expect(settings.recording == .region)
        #expect(settings.isRecording(.region))
        #expect(!settings.isRecording(.window))
        #expect(!settings.isRecording(.fullScreen))
        #expect(fake.events == pausing)
        #expect(fake.registered.isEmpty)
    }

    @Test("only what is registered is paused: not an action with no shortcut or one not in effect")
    func recordingPausesWhatIsRegistered() {
        let fake = Fake()
        let settings = fake.makeSettings(
            [.region: .region, .window: .window], notInEffect: [.window])

        settings.beginRecording(.fullScreen)

        #expect(fake.events == ["unregister(region)"])
    }

    @Test("beginning to record the same action twice pauses once")
    func beginningTwice() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.beginRecording(.window)
        settings.beginRecording(.window)

        #expect(fake.events == pausing)
    }

    @Test(
        "starting on another action while recording moves recording there, with the hot keys paused"
    )
    func switchingRows() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.region)
        settings.handle(.notAShortcut)
        #expect(settings.notice == .notAShortcut)

        settings.beginRecording(.window)

        #expect(settings.recording == .window)
        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
        // Nothing was put back and paused again in between.
        #expect(fake.events == pausing)
    }

    @Test("a key press that arrives when nothing is recording changes nothing")
    func inputWhileIdle() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.handle(.accept(other))
        settings.handle(.clear)
        settings.handle(.cancel)
        settings.handle(.notAShortcut)
        settings.cancelRecording()

        #expect(settings.bindings == Fake.defaults)
        #expect(settings.notice == nil)
        #expect(fake.events.isEmpty)
    }

    // MARK: - Recording a combination

    @Test("a new combination is registered, saved and shown, and the others are put back")
    func acceptsANewShortcut() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)

        settings.handle(.accept(other))

        #expect(settings.binding(for: .fullScreen) == other)
        #expect(settings.binding(for: .region) == .region)
        #expect(settings.binding(for: .window) == .window)
        #expect(settings.recording == nil)
        #expect(settings.notInEffect.isEmpty)
        #expect(settings.notice == nil)
        #expect(
            fake.events == pausing + [
                "register(fullScreen ⇧⌘G)", "save(fullScreen ⇧⌘G)",
                "register(region ⌃⌥A)", "register(window ⌃⌥S)",
            ])
        #expect(fake.registered == [.region: .region, .window: .window, .fullScreen: other])
    }

    @Test("a function key with no modifier is recorded like any other shortcut (ADR-038)")
    func recordsAPlainFunctionKey() {
        let fake = Fake()
        let settings = fake.makeSettings()
        let f1 = HotKeyBinding(keyCode: UInt32(kVK_F1), modifiers: [])
        settings.beginRecording(.window)

        settings.handle(.accept(f1))

        #expect(settings.binding(for: .window) == f1)
        #expect(settings.recording == nil)
        #expect(settings.notice == nil)
        #expect(fake.saved[.window] == .some(f1))
        #expect(fake.registered[.window] == f1)
        #expect(
            fake.events == pausing + [
                "register(window F1)", "save(window F1)",
                "register(region ⌃⌥A)", "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("each action can be recorded", arguments: HotKeyAction.allCases)
    func everyActionCanBeRecorded(kind: HotKeyAction) {
        let fake = Fake()
        let settings = fake.makeSettings(Fake.everyAction)
        settings.beginRecording(kind)

        settings.handle(.accept(other))

        #expect(settings.binding(for: kind) == other)
        #expect(fake.saved[kind] == .some(other))
        #expect(fake.saved.count == 1)
        #expect(fake.registered[kind] == other)
        #expect(fake.registered.count == Kind.allCases.count)
    }

    @Test("the same combination is registered again, with no check and no notice")
    func sameCombination() {
        let fake = Fake()
        // The default may be one macOS uses itself; it was reported at launch, and the user
        // recording it again is not told off a second time.
        fake.systemShortcuts = [.fullScreen]
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)

        settings.handle(.accept(.fullScreen))

        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(settings.notice == nil)
        #expect(
            fake.events == pausing + [
                "register(fullScreen ⌃⌥D)", "register(region ⌃⌥A)", "register(window ⌃⌥S)",
            ])
    }

    @Test("a macOS system shortcut is rejected, and everything that was working works again")
    func rejectsASystemShortcut() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording(.window)

        settings.handle(.accept(other))

        #expect(settings.bindings == Fake.defaults)
        #expect(settings.recording == nil)
        #expect(settings.notice == .system(other))
        #expect(settings.noticeKind == .window)
        #expect(fake.events == pausing + restoring)
        #expect(fake.registered == Fake.defaults)
    }

    @Test("rejecting a system shortcut for an action with none leaves it unset")
    func rejectsASystemShortcutWhenUnset() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings([.region: .region, .fullScreen: .fullScreen])
        settings.beginRecording(.window)

        settings.handle(.accept(other))

        #expect(settings.binding(for: .window) == nil)
        #expect(settings.notice == .system(other))
        #expect(
            fake.events == [
                "unregister(region)", "unregister(fullScreen)",
                "register(region ⌃⌥A)", "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("a combination macOS refuses is not saved, and everything that was working is back")
    func rejectsARefusedShortcut() {
        let fake = Fake()
        fake.refuse(other, for: [.fullScreen])
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)

        settings.handle(.accept(other))

        #expect(settings.bindings == Fake.defaults)
        #expect(settings.notInEffect.isEmpty)
        #expect(settings.notice == .refused(other))
        #expect(settings.noticeKind == .fullScreen)
        #expect(fake.events == pausing + ["register(fullScreen ⇧⌘G)"] + restoring)
        #expect(fake.saved.isEmpty)
        #expect(fake.registered == Fake.defaults)
    }

    @Test("a refused combination for an action with none leaves it unset")
    func rejectsARefusedShortcutWhenUnset() {
        let fake = Fake()
        fake.refuse(other, for: [.window])
        let settings = fake.makeSettings([.region: .region])
        settings.beginRecording(.window)

        settings.handle(.accept(other))

        #expect(settings.binding(for: .window) == nil)
        #expect(settings.notice == .refused(other))
        #expect(
            fake.events == [
                "unregister(region)", "register(window ⇧⌘G)", "register(region ⌃⌥A)",
            ])
    }

    @Test("a refused combination while the saved one is not in effect leaves it not in effect")
    func refusedWhileNotInEffect() {
        let fake = Fake()
        fake.refuse(other, for: [.fullScreen])
        let settings = fake.makeSettings(notInEffect: [.fullScreen])
        settings.beginRecording(.fullScreen)

        settings.handle(.accept(other))

        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(settings.isNotInEffect(.fullScreen))
        #expect(settings.notice == .refused(other))
        // The saved one was not registered before, so it is not registered now.
        #expect(
            fake.events == [
                "unregister(region)", "unregister(window)", "register(fullScreen ⇧⌘G)",
                "register(region ⌃⌥A)", "register(window ⌃⌥S)",
            ])
    }

    @Test("a combination that works while the saved one is not in effect ends the warning")
    func successWhileNotInEffect() {
        let fake = Fake()
        let settings = fake.makeSettings(notInEffect: [.window])
        settings.beginRecording(.window)

        settings.handle(.accept(other))

        #expect(settings.binding(for: .window) == other)
        #expect(!settings.isNotInEffect(.window))
    }

    @Test("a key that is no shortcut is explained under that action, and recording goes on")
    func notAShortcut() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.region)

        settings.handle(.notAShortcut)

        #expect(settings.recording == .region)
        #expect(settings.notice == .notAShortcut)
        #expect(settings.noticeKind == .region)
        #expect(fake.events == pausing)
    }

    // MARK: - Notices

    @Test("a later try replaces the explanation, and a successful one removes it")
    func noticeLastsUntilTheNextTry() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)
        settings.handle(.accept(other))
        #expect(settings.notice == .system(other))

        settings.beginRecording(.fullScreen)
        #expect(settings.notice == nil)
        settings.handle(.notAShortcut)
        #expect(settings.notice == .notAShortcut)
        settings.handle(.accept(HotKeyBinding(keyCode: 0, modifiers: [.command])))
        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
    }

    @Test("starting to record any action clears the notice of another one")
    func recordingElsewhereClearsTheNotice() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording(.region)
        settings.handle(.accept(other))
        #expect(settings.noticeKind == .region)

        settings.beginRecording(.window)

        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
    }

    @Test("leaving the page removes the notice")
    func leavingThePage() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings()
        settings.beginRecording(.window)
        settings.handle(.accept(other))

        settings.clearNotice()

        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
    }

    // MARK: - Another action's combination

    @Test("recording the combination of another action takes it, and the other action has none")
    func takesTheCombinationOfAnotherAction() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.window)

        settings.handle(.accept(.region))

        #expect(settings.binding(for: .window) == .region)
        #expect(settings.binding(for: .region) == nil)
        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(settings.notice == .taken(.region, from: .region))
        #expect(settings.noticeKind == .window)
        #expect(
            fake.events == pausing + [
                "register(window ⌃⌥A)", "save(window ⌃⌥A)", "save(region nil)",
                "register(fullScreen ⌃⌥D)",
            ])
        // The action that lost the combination has nothing registered: it can no longer take a
        // screenshot, and the one that took it is the one that does.
        #expect(fake.registered == [.window: .region, .fullScreen: .fullScreen])
        #expect(fake.saved[.window] == .some(.region))
        #expect(fake.saved[.region] == .some(nil))
    }

    @Test("every pair of actions can take the combination of the other")
    func everyPairCanTake() throws {
        for taker in Kind.allCases {
            for loser in Kind.allCases where loser != taker {
                let fake = Fake()
                let settings = fake.makeSettings(Fake.everyAction)
                let combination = try #require(Fake.everyAction[loser])
                settings.beginRecording(taker)

                settings.handle(.accept(combination))

                #expect(settings.binding(for: taker) == combination)
                #expect(settings.binding(for: loser) == nil)
                #expect(settings.notice == .taken(combination, from: loser))
                #expect(settings.noticeKind == taker)
                #expect(fake.registered[taker] == combination)
                #expect(fake.registered[loser] == nil)
            }
        }
    }

    @Test(
        "an action whose shortcut is not in effect gives it up the same way, and its warning goes")
    func takesTheCombinationOfAnActionNotInEffect() {
        let fake = Fake()
        let settings = fake.makeSettings(notInEffect: [.region])
        settings.beginRecording(.window)

        settings.handle(.accept(.region))

        #expect(settings.binding(for: .window) == .region)
        #expect(settings.binding(for: .region) == nil)
        #expect(!settings.isNotInEffect(.region))
        #expect(settings.notice == .taken(.region, from: .region))
        #expect(fake.saved[.region] == .some(nil))
    }

    @Test("the combination is taken only if macOS accepts it: then the other action keeps it")
    func refusalMeansNoTaking() {
        let fake = Fake()
        fake.refuse(.region, for: [.window])
        let settings = fake.makeSettings()
        settings.beginRecording(.window)

        settings.handle(.accept(.region))

        #expect(settings.bindings == Fake.defaults)
        // Only the refusal is said, and nothing is saved.
        #expect(settings.notice == .refused(.region))
        #expect(settings.noticeKind == .window)
        #expect(fake.saved.isEmpty)
        #expect(fake.events == pausing + ["register(window ⌃⌥A)"] + restoring)
    }

    @Test("a combination that is macOS's own is rejected before it is taken from anyone")
    func systemCheckComesFirst() {
        let fake = Fake()
        fake.systemShortcuts = [.region]
        let settings = fake.makeSettings()
        settings.beginRecording(.window)

        settings.handle(.accept(.region))

        #expect(settings.bindings == Fake.defaults)
        #expect(settings.notice == .system(.region))
        #expect(fake.saved.isEmpty)
    }

    @Test("recording the combination an action already has is not a conflict with itself")
    func ownCombinationIsNoConflict() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.region)

        settings.handle(.accept(.region))

        #expect(settings.bindings == Fake.defaults)
        #expect(settings.notice == nil)
        #expect(fake.saved.isEmpty)
    }

    @Test("whatever is recorded, no two actions ever hold the same combination")
    func combinationsStayDistinct() {
        let fake = Fake()
        let settings = fake.makeSettings()
        let pool = [HotKeyBinding.region, .window, .fullScreen, other, another]

        for kind in [Kind.region, .window, .fullScreen, .window, .region, .fullScreen, .region] {
            for combination in pool {
                settings.beginRecording(kind)
                settings.handle(.accept(combination))

                let held = settings.bindings.values
                #expect(Set(held).count == held.count)
                // What is registered is what is saved: nothing was refused, so everything that
                // is set is in effect.
                #expect(fake.registered == settings.bindings)
                #expect(settings.notInEffect.isEmpty)
            }
        }
    }

    // MARK: - Leaving without a new shortcut

    @Test("Esc ends recording and everything that was working works again")
    func cancel() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.window)

        settings.handle(.cancel)

        #expect(!settings.isRecording)
        #expect(settings.bindings == Fake.defaults)
        #expect(fake.events == pausing + restoring)
        #expect(fake.registered == Fake.defaults)
    }

    @Test("every other way out of recording cancels it the same way")
    func cancelRecordingDirectly() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.region)
        settings.handle(.notAShortcut)

        settings.cancelRecording()

        #expect(!settings.isRecording)
        // The explanation belonged to the try that was given up.
        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
        #expect(fake.events == pausing + restoring)
    }

    @Test("cancelling puts back only what was in effect")
    func cancelRegistersNothingWhenThereWasNothingInEffect() {
        let fake = Fake()
        let settings = fake.makeSettings(
            [.window: .window, .fullScreen: .fullScreen], notInEffect: [.window])
        settings.beginRecording(.region)
        fake.events = []

        settings.cancelRecording()

        // The window shortcut was not registered before, and the region one is not set.
        #expect(fake.events == ["register(fullScreen ⌃⌥D)"])
        #expect(settings.isNotInEffect(.window))
    }

    @Test(
        "if a shortcut cannot be put back after a cancel, only that one is shown as not in effect")
    func cancelCannotRestore() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.region)
        fake.refuse(.window, for: [.window])

        settings.cancelRecording()

        #expect(settings.isNotInEffect(.window))
        #expect(!settings.isNotInEffect(.region))
        #expect(!settings.isNotInEffect(.fullScreen))
        #expect(settings.binding(for: .window) == .window)
        #expect(fake.registered == [.region: .region, .fullScreen: .fullScreen])
    }

    // MARK: - Clearing

    @Test("Delete removes the shortcut: it is saved as not set, and the others are put back")
    func clear() {
        let fake = Fake()
        let settings = fake.makeSettings()
        settings.beginRecording(.fullScreen)

        settings.handle(.clear)

        #expect(settings.binding(for: .fullScreen) == nil)
        #expect(settings.binding(for: .region) == .region)
        #expect(settings.binding(for: .window) == .window)
        #expect(!settings.isRecording)
        #expect(!settings.isNotInEffect(.fullScreen))
        #expect(settings.notice == nil)
        #expect(
            fake.events == pausing + [
                "save(fullScreen nil)", "register(region ⌃⌥A)", "register(window ⌃⌥S)",
            ])
        #expect(fake.registered == [.region: .region, .window: .window])
    }

    @Test("clearing a shortcut that was not in effect ends the warning")
    func clearWhileNotInEffect() {
        let settings = Fake().makeSettings(notInEffect: [.region])
        settings.beginRecording(.region)

        settings.handle(.clear)

        #expect(!settings.isNotInEffect(.region))
        #expect(settings.binding(for: .region) == nil)
    }

    @Test("clearing never takes anything from another action")
    func clearIsNoConflict() {
        let settings = Fake().makeSettings([.region: .region, .window: .window])
        settings.beginRecording(.window)

        settings.handle(.clear)

        #expect(settings.bindings == [.region: .region])
        #expect(settings.notice == nil)
    }

    // MARK: - Restore default

    @Test("Restore Default goes through the same checks as a recorded shortcut")
    func resetToDefault() {
        let fake = Fake()
        let settings = fake.makeSettings([
            .region: .region, .window: .window, .fullScreen: other,
        ])
        #expect(settings.canReset(.fullScreen))

        settings.resetToDefault(.fullScreen)

        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(
            fake.events == pausing + [
                "register(fullScreen ⌃⌥D)", "save(fullScreen ⌃⌥D)", "register(region ⌃⌥A)",
                "register(window ⌃⌥S)",
            ])
        #expect(fake.registered == Fake.defaults)
    }

    @Test("Restore Default does not change a shortcut that it cannot register")
    func resetIsRefused() {
        let fake = Fake()
        fake.refuse(.fullScreen, for: [.fullScreen])
        let settings = fake.makeSettings([
            .region: .region, .window: .window, .fullScreen: other,
        ])

        settings.resetToDefault(.fullScreen)

        #expect(settings.binding(for: .fullScreen) == other)
        #expect(settings.notice == .refused(.fullScreen))
        #expect(settings.noticeKind == .fullScreen)
        #expect(fake.registered == [.region: .region, .window: .window, .fullScreen: other])
    }

    @Test("Restore Default takes the default from the action that uses it now")
    func resetTakesTheDefault() {
        let fake = Fake()
        // The region action was set to ⌃⌥D, the default of the full-screen action, which has
        // another combination now.
        let settings = fake.makeSettings([
            .region: .fullScreen, .window: .window, .fullScreen: other,
        ])

        settings.resetToDefault(.fullScreen)

        #expect(settings.binding(for: .fullScreen) == .fullScreen)
        #expect(settings.binding(for: .region) == nil)
        #expect(settings.notice == .taken(.fullScreen, from: .region))
        #expect(settings.noticeKind == .fullScreen)
        #expect(fake.saved[.fullScreen] == .some(.fullScreen))
        #expect(fake.saved[.region] == .some(nil))
        #expect(fake.registered == [.window: .window, .fullScreen: .fullScreen])
    }

    @Test("Restore Default is for when the shortcut is something else, or not set")
    func canReset() {
        let fake = Fake()
        #expect(!fake.makeSettings().canReset(.region))
        #expect(!fake.makeSettings().canReset(.fullScreen))
        #expect(fake.makeSettings([.region: other]).canReset(.region))
        #expect(fake.makeSettings([:]).canReset(.fullScreen))
        #expect(!fake.makeSettings([.recents: .recents]).canReset(.recents))
        #expect(fake.makeSettings([:]).canReset(.recents))
    }

    @Test("Restore Default of the drawer brings back Control-Option-R")
    func drawerResetToItsDefault() {
        let fake = Fake()
        let settings = fake.makeSettings([.recents: other])

        settings.resetToDefault(.recents)

        #expect(settings.binding(for: .recents) == .recents)
        #expect(fake.saved[.recents] == .some(.recents))
        #expect(
            fake.events == [
                "unregister(recents)", "register(recents ⌃⌥R)", "save(recents ⌃⌥R)",
            ])
        #expect(!settings.canReset(.recents))
    }

    @Test(
        "the window and scrolling captures have no default: Restore Default is for when they have a shortcut",
        arguments: [HotKeyAction.window, .scroll])
    func canResetWithNoDefault(kind: HotKeyAction) {
        let fake = Fake()
        #expect(!fake.makeSettings([.region: .region, .fullScreen: .fullScreen]).canReset(kind))
        #expect(!fake.makeSettings([:]).canReset(kind))
        #expect(fake.makeSettings(Fake.everyAction).canReset(kind))
    }

    @Test("Restore Default of the window capture, which has no default, takes its shortcut away")
    func windowResetToNoDefault() {
        let fake = Fake()
        let settings = fake.makeSettings(Fake.everyAction)

        settings.resetToDefault(.window)

        #expect(settings.binding(for: .window) == nil)
        #expect(settings.bindings == Fake.everyAction.filter { $0.key != .window })
        #expect(fake.events == ["unregister(window)", "save(window nil)"])
        #expect(fake.saved[.window] == .some(nil))
        #expect(settings.notice == nil)
        #expect(!settings.canReset(.window))
    }

    @Test("Restore Default of a capture with no default takes its shortcut away, and nothing else")
    func resetToNoDefault() {
        let fake = Fake()
        let settings = fake.makeSettings(Fake.everyAction)

        settings.resetToDefault(.scroll)

        let others = Fake.everyAction.filter { $0.key != .scroll }
        #expect(settings.binding(for: .scroll) == nil)
        #expect(settings.bindings == others)
        #expect(fake.events == ["unregister(scroll)", "save(scroll nil)"])
        #expect(fake.registered == others)
        #expect(fake.saved[.scroll] == .some(nil))
        #expect(settings.notice == nil)
        #expect(!settings.canReset(.scroll))
    }

    @Test(
        "Restore Default of a capture with no default clears the warning that its shortcut is off")
    func resetToNoDefaultWhenNotInEffect() {
        let fake = Fake()
        let settings = fake.makeSettings(Fake.everyAction, notInEffect: [.scroll])
        #expect(settings.isNotInEffect(.scroll))

        settings.resetToDefault(.scroll)

        #expect(settings.binding(for: .scroll) == nil)
        #expect(!settings.isNotInEffect(.scroll))
        // Nothing was registered for it, so there is nothing to let go of.
        #expect(fake.events == ["save(scroll nil)"])
    }

    @Test("Restore Default of a capture with no default clears the notice that was about it")
    func resetToNoDefaultClearsTheNotice() {
        let fake = Fake()
        fake.systemShortcuts = [other]
        let settings = fake.makeSettings(Fake.everyAction)
        settings.beginRecording(.scroll)
        settings.handle(.accept(other))
        #expect(settings.notice == .system(other))
        #expect(settings.noticeKind == .scroll)

        settings.resetToDefault(.scroll)

        #expect(settings.notice == nil)
        #expect(settings.noticeKind == nil)
        #expect(settings.binding(for: .scroll) == nil)
    }

    @Test("Restore Default of a capture with no default does nothing while recording")
    func resetToNoDefaultWhileRecording() {
        let fake = Fake()
        let settings = fake.makeSettings(Fake.everyAction)
        settings.beginRecording(.window)
        fake.events = []

        settings.resetToDefault(.scroll)

        #expect(fake.events.isEmpty)
        #expect(settings.binding(for: .scroll) == Fake.scrolling)
    }

    @Test("Restore Default does nothing when the shortcut is the default already")
    func resetOfTheDefault() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.resetToDefault(.region)

        #expect(fake.events.isEmpty)
        #expect(settings.notice == nil)
    }

    @Test("Restore Default does nothing while another shortcut is being recorded")
    func resetWhileRecording() {
        let fake = Fake()
        let settings = fake.makeSettings([
            .region: other, .window: .window, .fullScreen: .fullScreen,
        ])
        settings.beginRecording(.window)
        fake.events = []

        settings.resetToDefault(.region)

        #expect(fake.events.isEmpty)
        #expect(settings.binding(for: .region) == other)
    }

    // MARK: - Try again

    @Test("trying again registers the saved shortcut, and the warning goes when it works")
    func retryWorks() {
        let fake = Fake()
        let settings = fake.makeSettings(notInEffect: [.window])

        settings.retry(.window)

        #expect(!settings.isNotInEffect(.window))
        #expect(fake.events == ["register(window ⌃⌥S)"])
    }

    @Test("the warning stays when trying again fails, and the other actions are left alone")
    func retryFails() {
        let fake = Fake()
        fake.refuse(.window, for: [.window])
        let settings = fake.makeSettings(notInEffect: [.window])

        settings.retry(.window)

        #expect(settings.isNotInEffect(.window))
        #expect(settings.binding(for: .window) == .window)
        #expect(fake.events == ["register(window ⌃⌥S)"])
    }

    @Test("trying again does nothing when the shortcut is in effect, or not set")
    func retryHasNothingToDo() {
        let fake = Fake()
        fake.makeSettings().retry(.region)
        fake.makeSettings([.region: .region]).retry(.window)

        #expect(fake.events.isEmpty)
    }

    @Test("trying again does nothing while recording: the hot keys stay paused")
    func retryWhileRecording() {
        let fake = Fake()
        let settings = fake.makeSettings(notInEffect: [.window])
        settings.beginRecording(.region)
        fake.events = []

        settings.retry(.window)

        // Registering now would give a hot key back to the user who is pressing keys to record,
        // and pressing the combination in use would take a screenshot.
        #expect(fake.events.isEmpty)
        #expect(settings.isRecording)
        #expect(settings.isNotInEffect(.window))
    }
}
