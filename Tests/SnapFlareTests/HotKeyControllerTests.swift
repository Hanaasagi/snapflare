import Testing

@testable import SnapFlare

/// Stand-ins for the hot key, the system shortcut list and the alerts. Everything the controller
/// does is written to `events`.
@MainActor
private final class Recorder {
    var events: [String] = []
    var systemShortcuts: [HotKeyBinding] = []
    /// Outcomes of successive registrations. When it runs out, registration succeeds.
    var registrationFailures: [HotKey.Failure] = []
    /// Answers to successive "try again?" alerts. When it runs out, the user declines.
    var retryAnswers: [Bool] = []

    func makeController() -> HotKeyController {
        HotKeyController(
            register: { [unowned self] binding in
                events.append("register(\(binding.displayString))")
                if !registrationFailures.isEmpty { throw registrationFailures.removeFirst() }
            },
            systemShortcuts: { [unowned self] in systemShortcuts },
            presenter: HotKeyController.Presenter(
                takenBySystem: { [unowned self] binding in
                    events.append("alert.system(\(binding.displayString))")
                },
                unavailable: { [unowned self] binding in
                    events.append("alert.unavailable(\(binding.displayString))")
                    return retryAnswers.isEmpty ? false : retryAnswers.removeFirst()
                }
            )
        )
    }
}

@MainActor
struct HotKeyControllerTests {
    private let refused = HotKey.Failure.registrationFailed(-9878)

    @Test("a free combination is simply registered")
    func registersWhenFree() {
        let recorder = Recorder()
        recorder.makeController().apply(.fullScreen)

        #expect(recorder.events == ["register(⌃⌥D)"])
    }

    @Test("a combination macOS uses itself is reported, and still registered")
    func reportsSystemShortcut() {
        let recorder = Recorder()
        recorder.systemShortcuts = [.fullScreen]
        recorder.makeController().apply(.fullScreen)

        #expect(recorder.events == ["alert.system(⌃⌥D)", "register(⌃⌥D)"])
    }

    @Test("other system shortcuts are not a conflict")
    func ignoresOtherSystemShortcuts() {
        let recorder = Recorder()
        recorder.systemShortcuts = [
            HotKeyBinding(keyCode: 0x02, modifiers: [.command]),
            HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option]),
        ]
        recorder.makeController().apply(.fullScreen)

        #expect(recorder.events == ["register(⌃⌥D)"])
    }

    @Test("a refused registration is offered again until it works")
    func retriesWhileTheUserAsks() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused, refused]
        recorder.retryAnswers = [true, true]
        recorder.makeController().apply(.fullScreen)

        #expect(
            recorder.events == [
                "register(⌃⌥D)", "alert.unavailable(⌃⌥D)",
                "register(⌃⌥D)", "alert.unavailable(⌃⌥D)",
                "register(⌃⌥D)",
            ])
    }

    @Test("declining to try again leaves the shortcut off")
    func stopsWhenTheUserDeclines() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [false]
        recorder.makeController().apply(.fullScreen)

        #expect(recorder.events == ["register(⌃⌥D)", "alert.unavailable(⌃⌥D)"])
    }

    @Test("apply says the shortcut is in place once it is registered")
    func reportsARegisteredShortcut() {
        let recorder = Recorder()

        #expect(recorder.makeController().apply(.fullScreen))
    }

    @Test("apply says the shortcut is in place when a retry works")
    func reportsARegisteredShortcutAfterARetry() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [true]

        #expect(recorder.makeController().apply(.fullScreen))
    }

    @Test("apply says the shortcut is not in place when the user declines to try again")
    func reportsAShortcutThatIsNotInPlace() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [false]

        #expect(!recorder.makeController().apply(.fullScreen))
    }
}
