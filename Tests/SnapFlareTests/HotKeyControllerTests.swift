import Testing

@testable import SnapFlare

/// Stand-ins for the hot keys, the system shortcut list and the alerts. Everything the controller
/// does is written to `events`.
@MainActor
private final class Recorder {
    var events: [String] = []
    var systemShortcuts: [HotKeyBinding] = []
    /// Outcomes of successive registrations. When it runs out, registration succeeds.
    var registrationFailures: [HotKey.Failure] = []
    /// Answers to successive "try again?" alerts. When it runs out, the user declines.
    var retryAnswers: [Bool] = []
    /// Who holds each combination that is registered. The system does not register one
    /// combination twice, so another action asking for it is refused.
    private var held: [HotKeyBinding: HotKeyAction] = [:]

    func makeController() -> HotKeyController {
        HotKeyController(
            register: { [unowned self] kind, binding in
                events.append("register(\(kind.rawValue) \(binding.displayString))")
                if !registrationFailures.isEmpty { throw registrationFailures.removeFirst() }
                if let holder = held[binding], holder != kind {
                    throw HotKey.Failure.registrationFailed(-9878)
                }
                held[binding] = kind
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
        recorder.makeController().apply(.fullScreen, for: .fullScreen)

        #expect(recorder.events == ["register(fullScreen ⌃⌥D)"])
    }

    @Test("a combination macOS uses itself is reported, and still registered")
    func reportsSystemShortcut() {
        let recorder = Recorder()
        recorder.systemShortcuts = [.fullScreen]
        recorder.makeController().apply(.fullScreen, for: .fullScreen)

        #expect(recorder.events == ["alert.system(⌃⌥D)", "register(fullScreen ⌃⌥D)"])
    }

    @Test("other system shortcuts are not a conflict")
    func ignoresOtherSystemShortcuts() {
        let recorder = Recorder()
        recorder.systemShortcuts = [
            HotKeyBinding(keyCode: 0x02, modifiers: [.command]),
            HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option]),
        ]
        recorder.makeController().apply(.fullScreen, for: .fullScreen)

        #expect(recorder.events == ["register(fullScreen ⌃⌥D)"])
    }

    @Test("a refused registration is offered again until it works")
    func retriesWhileTheUserAsks() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused, refused]
        recorder.retryAnswers = [true, true]
        recorder.makeController().apply(.fullScreen, for: .fullScreen)

        #expect(
            recorder.events == [
                "register(fullScreen ⌃⌥D)", "alert.unavailable(⌃⌥D)",
                "register(fullScreen ⌃⌥D)", "alert.unavailable(⌃⌥D)",
                "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("declining to try again leaves the shortcut off")
    func stopsWhenTheUserDeclines() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [false]
        recorder.makeController().apply(.fullScreen, for: .fullScreen)

        #expect(
            recorder.events == ["register(fullScreen ⌃⌥D)", "alert.unavailable(⌃⌥D)"])
    }

    @Test("apply says the shortcut is in place once it is registered")
    func reportsARegisteredShortcut() {
        let recorder = Recorder()

        #expect(recorder.makeController().apply(.fullScreen, for: .fullScreen))
    }

    @Test("apply says the shortcut is in place when a retry works")
    func reportsARegisteredShortcutAfterARetry() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [true]

        #expect(recorder.makeController().apply(.fullScreen, for: .fullScreen))
    }

    @Test("apply says the shortcut is not in place when the user declines to try again")
    func reportsAShortcutThatIsNotInPlace() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [false]

        #expect(!recorder.makeController().apply(.fullScreen, for: .fullScreen))
    }

    // MARK: - At launch

    @Test("at launch the shortcuts are registered region first, then window, then full screen")
    func launchOrder() {
        let recorder = Recorder()

        let notInPlace = recorder.makeController().applyAtLaunch([
            .fullScreen: .fullScreen, .window: .window, .region: .region,
        ])

        #expect(notInPlace.isEmpty)
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "register(window ⌃⌥S)", "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("a scrolling shortcut the user set is registered last, after the other three")
    func launchOrderWithScrolling() {
        let recorder = Recorder()
        // Control-Option-F: no default of the scrolling capture, but one the user may set.
        let scrolling = HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option])

        let notInPlace = recorder.makeController().applyAtLaunch([
            .scroll: scrolling, .fullScreen: .fullScreen, .window: .window, .region: .region,
        ])

        #expect(notInPlace.isEmpty)
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "register(window ⌃⌥S)", "register(fullScreen ⌃⌥D)",
                "register(scroll ⌃⌥F)",
            ])
    }

    @Test("the shortcut of the drawer is registered last, after every capture")
    func launchOrderEndsWithTheDrawer() {
        let recorder = Recorder()
        let scrolling = HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option])

        let notInPlace = recorder.makeController().applyAtLaunch([
            .recents: .recents, .scroll: scrolling, .fullScreen: .fullScreen, .window: .window,
            .region: .region,
        ])

        #expect(notInPlace.isEmpty)
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "register(window ⌃⌥S)", "register(fullScreen ⌃⌥D)",
                "register(scroll ⌃⌥F)", "register(recents ⌃⌥R)",
            ])
    }

    @Test("a drawer shortcut that macOS refuses is offered again, and reported back when declined")
    func launchReportsTheDrawerWhenRefused() {
        let recorder = Recorder()
        recorder.retryAnswers = [false]

        // The drawer asks for the combination that the capture holds: the system refuses it.
        let notInPlace = recorder.makeController().applyAtLaunch([
            .region: .region, .recents: .region,
        ])

        #expect(notInPlace == [.recents])
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "register(recents ⌃⌥A)", "alert.unavailable(⌃⌥A)",
            ])
    }

    @Test("a shortcut that was removed is skipped, and nothing is said about it")
    func launchSkipsAShortcutThatIsNotSet() {
        let recorder = Recorder()

        let notInPlace = recorder.makeController().applyAtLaunch([
            .region: .region, .fullScreen: .fullScreen,
        ])

        #expect(notInPlace.isEmpty)
        #expect(recorder.events == ["register(region ⌃⌥A)", "register(fullScreen ⌃⌥D)"])
    }

    @Test("with no shortcut at all nothing is registered and nothing is said")
    func launchWithNothing() {
        let recorder = Recorder()

        #expect(recorder.makeController().applyAtLaunch([:]).isEmpty)
        #expect(recorder.events.isEmpty)
    }

    @Test("one that cannot be registered does not keep the others from it, and is reported back")
    func launchGoesOnAfterAFailure() {
        let recorder = Recorder()
        // The first registration, the region one, is the one that fails.
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [false]

        let notInPlace = recorder.makeController().applyAtLaunch([
            .region: .region, .window: .window, .fullScreen: .fullScreen,
        ])

        #expect(notInPlace == [.region])
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "alert.unavailable(⌃⌥A)", "register(window ⌃⌥S)",
                "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("a failure that the user retries successfully is not reported back")
    func launchRetryWorks() {
        let recorder = Recorder()
        recorder.registrationFailures = [refused]
        recorder.retryAnswers = [true]

        let notInPlace = recorder.makeController().applyAtLaunch([.window: .window])

        #expect(notInPlace.isEmpty)
        #expect(
            recorder.events == [
                "register(window ⌃⌥S)", "alert.unavailable(⌃⌥S)", "register(window ⌃⌥S)",
            ])
    }

    @Test("two shortcuts that were saved with the same combination: the later one is refused")
    func launchWithTheSameCombinationTwice() {
        let recorder = Recorder()
        recorder.retryAnswers = [false]

        let notInPlace = recorder.makeController().applyAtLaunch([
            .region: .region, .window: .region, .fullScreen: .fullScreen,
        ])

        // The window shortcut asks for ⌃⌥A after the region one has it: the system refuses.
        #expect(notInPlace == [.window])
        #expect(
            recorder.events == [
                "register(region ⌃⌥A)", "register(window ⌃⌥A)", "alert.unavailable(⌃⌥A)",
                "register(fullScreen ⌃⌥D)",
            ])
    }

    @Test("every shortcut that macOS uses itself is reported, each when it is registered")
    func launchReportsSystemShortcuts() {
        let recorder = Recorder()
        recorder.systemShortcuts = [.region, .fullScreen]

        let notInPlace = recorder.makeController().applyAtLaunch([
            .region: .region, .window: .window, .fullScreen: .fullScreen,
        ])

        #expect(notInPlace.isEmpty)
        #expect(
            recorder.events == [
                "alert.system(⌃⌥A)", "register(region ⌃⌥A)", "register(window ⌃⌥S)",
                "alert.system(⌃⌥D)", "register(fullScreen ⌃⌥D)",
            ])
    }
}
