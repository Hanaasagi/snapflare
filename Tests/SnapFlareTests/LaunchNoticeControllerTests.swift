import AppKit
import Testing

@testable import SnapFlare

/// A window that only writes down what it was asked to do, and whose fades the test finishes.
@MainActor
final class FakeLaunchNoticePanel: LaunchNoticePanelDriving {
    enum Call: Equatable {
        case size(saying: String)
        case orderIn(saying: String, frame: CGRect, alpha: CGFloat)
        case fade(to: CGFloat, duration: TimeInterval)
        case orderOut
    }

    /// How large the notice says it is.
    var noticeSize = CGSize(width: 260, height: 72)
    private(set) var calls: [Call] = []
    private var pending: [@MainActor () -> Void] = []

    func size(saying text: String, hint: String?) -> CGSize {
        calls.append(.size(saying: Self.said(text, hint)))
        return noticeSize
    }

    func orderIn(saying text: String, hint: String?, at frame: CGRect, alpha: CGFloat) {
        calls.append(.orderIn(saying: Self.said(text, hint), frame: frame, alpha: alpha))
    }

    /// What the notice says: the line, and the hint on a line of its own under it.
    private static func said(_ text: String, _ hint: String?) -> String {
        hint.map { text + "\n" + $0 } ?? text
    }

    func fade(to alpha: CGFloat, duration: TimeInterval, completion: (@MainActor () -> Void)?) {
        calls.append(.fade(to: alpha, duration: duration))
        if let completion { pending.append(completion) }
    }

    func orderOut() {
        calls.append(.orderOut)
    }

    /// The fades end, the first one first.
    func finishFades() {
        let ended = pending
        pending = []
        for completion in ended { completion() }
    }

    /// How many times the notice was taken off the screen.
    var orderOutCount: Int { calls.filter { $0 == .orderOut }.count }
}

/// A clock whose work cannot be stopped: what was scheduled runs when the test says so, cancelled
/// or not. It stands for a wait that was over a moment before the notice that cancels it came.
@MainActor
private final class UncancellableScheduler: Scheduler {
    private var actions: [@MainActor () -> Void] = []

    func schedule(
        after delay: TimeInterval, every interval: TimeInterval?,
        _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork {
        actions.append(action)
        return ScheduledWork {}
    }

    /// Runs everything that was scheduled, the oldest first.
    func runAll() {
        let due = actions
        actions = []
        for action in due { action() }
    }
}

/// How the notice comes, stays and goes (F-015): it fades in at the top of the display the mouse
/// is on, stays, fades out, and is gone in 2.5 seconds; with Reduce Motion it does not fade.
@MainActor
@Suite("LaunchNoticeController")
struct LaunchNoticeControllerTests {
    private static let main = LaunchNoticeController.Display(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875))
    private static let second = LaunchNoticeController.Display(
        frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1440, y: 0, width: 1920, height: 1055))

    private let fadeIn = FakeLaunchNoticePanel.Call.fade(
        to: 1, duration: LaunchNoticeController.fadeIn)
    private let fadeOut = FakeLaunchNoticePanel.Call.fade(
        to: 0, duration: LaunchNoticeController.fadeOut)

    @MainActor
    private final class Harness {
        let panel = FakeLaunchNoticePanel()
        let scheduler = ManualScheduler()
        var displays = [LaunchNoticeControllerTests.main]
        var mouse = CGPoint(x: 100, y: 100)
        var reduceMotion = false
        var line = "SnapFlare is running"
        var hint: String?
        var duration = LaunchNoticeController.duration
        var announced: [String] = []
    }

    private func make(
        configure: (Harness) -> Void = { _ in }
    ) -> (LaunchNoticeController, Harness) {
        let harness = Harness()
        configure(harness)
        let controller = LaunchNoticeController(
            panel: harness.panel, scheduler: harness.scheduler,
            text: { harness.line }, hint: { harness.hint }, duration: harness.duration,
            displays: { harness.displays }, mouse: { harness.mouse },
            reduceMotion: { harness.reduceMotion },
            announce: { harness.announced.append($0) })
        return (controller, harness)
    }

    // MARK: Coming

    @Test("it comes at the top and in the middle of the display, from nothing, and fades in")
    func comes() {
        let (controller, harness) = make()

        controller.show()

        #expect(
            harness.panel.calls == [
                .size(saying: "SnapFlare is running"),
                .orderIn(
                    saying: "SnapFlare is running",
                    frame: CGRect(x: 590, y: 779, width: 260, height: 72), alpha: 0),
                fadeIn,
            ])
    }

    @Test("it is read out once, as it comes")
    func announced() {
        let (controller, harness) = make()

        controller.show()
        harness.scheduler.advance(by: 10)

        #expect(harness.announced == ["SnapFlare is running"])
    }

    @Test("it says what the text of the moment says")
    func theLineOfTheMoment() {
        let (controller, harness) = make { $0.line = "SnapFlare 已在运行" }

        controller.show()

        #expect(harness.announced == ["SnapFlare 已在运行"])
        #expect(harness.panel.calls.contains(.size(saying: "SnapFlare 已在运行")))
    }

    @Test("it is on the display the mouse is on")
    func onTheDisplayOfTheMouse() {
        let (controller, harness) = make {
            $0.displays = [Self.main, Self.second]
            $0.mouse = CGPoint(x: 2000, y: 500)
        }

        controller.show()

        // The second display starts at 1440, is 1920 wide, and its usable area ends at 1055.
        #expect(
            harness.panel.calls.contains(
                .orderIn(
                    saying: "SnapFlare is running",
                    frame: CGRect(x: 2270, y: 959, width: 260, height: 72), alpha: 0)))
    }

    @Test("with no display it shows nothing, says nothing and waits for nothing")
    func noDisplay() {
        let (controller, harness) = make { $0.displays = [] }

        controller.show()

        #expect(harness.panel.calls.isEmpty)
        #expect(harness.announced.isEmpty)
        #expect(harness.scheduler.pending == 0)
    }

    // MARK: Staying and going

    @Test("it stays until a fade out of its last quarter second, and is gone at 2.5 seconds")
    func staysAndGoes() {
        let (controller, harness) = make()
        controller.show()
        let afterComing = harness.panel.calls.count

        harness.scheduler.advance(by: 2.2)
        #expect(harness.panel.calls.count == afterComing)

        harness.scheduler.advance(by: 0.05)
        #expect(harness.panel.calls.count == afterComing + 1)
        #expect(harness.panel.calls.last == fadeOut)
        #expect(harness.panel.orderOutCount == 0)

        // The fade begins at 2.25 seconds and takes a quarter of one.
        #expect(abs(harness.scheduler.now + LaunchNoticeController.fadeOut - 2.5) < 1e-9)
        harness.panel.finishFades()
        #expect(harness.panel.orderOutCount == 1)
    }

    @Test("with Reduce Motion it comes at once, without a fade, and goes at 2.5 seconds")
    func reduceMotion() {
        let (controller, harness) = make { $0.reduceMotion = true }

        controller.show()

        #expect(
            harness.panel.calls == [
                .size(saying: "SnapFlare is running"),
                .orderIn(
                    saying: "SnapFlare is running",
                    frame: CGRect(x: 590, y: 779, width: 260, height: 72), alpha: 1),
            ])

        harness.scheduler.advance(by: 2.4)
        #expect(harness.panel.orderOutCount == 0)
        harness.scheduler.advance(by: 0.1)
        #expect(harness.panel.orderOutCount == 1)
        #expect(!harness.panel.calls.contains(fadeIn))
        #expect(!harness.panel.calls.contains(fadeOut))
    }

    // MARK: A hint, a longer stay, and being gone

    @Test("a hint goes to the window with the line, and is read out after it")
    func hint() {
        let (controller, harness) = make {
            $0.line = "Another copy of SnapFlare is already running"
            $0.hint = "Quit it first, then open SnapFlare again."
        }

        controller.show()

        let said =
            "Another copy of SnapFlare is already running\nQuit it first, then open SnapFlare again."
        #expect(harness.panel.calls.contains(.size(saying: said)))
        #expect(
            harness.panel.calls.contains(
                .orderIn(
                    saying: said, frame: CGRect(x: 590, y: 779, width: 260, height: 72),
                    alpha: 0)))
        #expect(
            harness.announced == [
                "Another copy of SnapFlare is already running. Quit it first, then open SnapFlare again."
            ])
    }

    @Test("the notice of a second copy stays four seconds, longer than the one of a start")
    func secondCopyStaysFourSeconds() {
        #expect(LaunchNoticeController.alreadyRunningDuration == 4)
        #expect(LaunchNoticeController.alreadyRunningDuration > LaunchNoticeController.duration)
    }

    @Test("the notice of a second copy, as the app builds it, says two lines for four seconds")
    func secondCopyAsBuilt() {
        let panel = FakeLaunchNoticePanel()
        let scheduler = ManualScheduler()
        let english = Locale(identifier: "en")
        let controller = LaunchNoticeController.alreadyRunning(
            panel: panel, scheduler: scheduler, locale: { english },
            displays: { [Self.main] }, mouse: { CGPoint(x: 100, y: 100) },
            reduceMotion: { false }, announce: { _ in })
        var gone = 0

        controller.show { gone += 1 }

        let lines = LaunchNoticeText.alreadyRunning(locale: english)
        let said = panel.calls.compactMap { call -> String? in
            if case .orderIn(let said, _, _) = call { return said }
            return nil
        }
        #expect(said == [lines.title + "\n" + lines.hint])
        scheduler.advance(by: 3.7)
        #expect(!panel.calls.contains(fadeOut))
        scheduler.advance(by: 0.05)
        #expect(panel.calls.last == fadeOut)
        panel.finishFades()
        #expect(panel.orderOutCount == 1)
        #expect(gone == 1)
    }

    @Test("the notice of a second copy that knows the process that runs says its number")
    func secondCopyNamesTheCopyThatRuns() {
        let panel = FakeLaunchNoticePanel()
        let english = Locale(identifier: "en")
        let controller = LaunchNoticeController.alreadyRunning(
            holder: 4321, panel: panel, scheduler: ManualScheduler(), locale: { english },
            displays: { [Self.main] }, mouse: { CGPoint(x: 100, y: 100) },
            reduceMotion: { false }, announce: { _ in })

        controller.show()

        let lines = LaunchNoticeText.alreadyRunning(locale: english, holder: 4321)
        let said = panel.calls.compactMap { call -> String? in
            if case .orderIn(let said, _, _) = call { return said }
            return nil
        }
        #expect(said == [lines.title + "\n" + lines.hint])
        #expect(lines.hint.contains("(pid: 4321)"))
    }

    @Test("a notice that is asked to stay four seconds fades out in the last quarter and is gone")
    func longerStay() {
        let (controller, harness) = make { $0.duration = 4 }
        controller.show()

        harness.scheduler.advance(by: 3.7)
        #expect(!harness.panel.calls.contains(fadeOut))

        harness.scheduler.advance(by: 0.05)
        #expect(harness.panel.calls.last == fadeOut)
        #expect(abs(harness.scheduler.now + LaunchNoticeController.fadeOut - 4) < 1e-9)
        harness.panel.finishFades()
        #expect(harness.panel.orderOutCount == 1)
    }

    @Test("it says it is gone when its fade out ends, and not before")
    func sayingGone() {
        let (controller, harness) = make()
        var gone = 0

        controller.show { gone += 1 }
        harness.scheduler.advance(by: 2.3)
        #expect(gone == 0)
        harness.panel.finishFades()

        #expect(gone == 1)
        #expect(harness.panel.orderOutCount == 1)
    }

    @Test("with no display it says at once that it is gone, for it never came")
    func noDisplayIsGone() {
        let (controller, harness) = make { $0.displays = [] }
        var gone = 0

        controller.show { gone += 1 }

        #expect(gone == 1)
        #expect(harness.panel.calls.isEmpty)
    }

    @Test("with Reduce Motion it says it is gone when it is taken off the screen")
    func sayingGoneWithReduceMotion() {
        let (controller, harness) = make { $0.reduceMotion = true }
        var gone = 0

        controller.show { gone += 1 }
        harness.scheduler.advance(by: 2.4)
        #expect(gone == 0)
        harness.scheduler.advance(by: 0.1)

        #expect(gone == 1)
    }

    @Test("a notice that a newer one took the place of does not say it is gone")
    func replacedNoticeIsNotGone() {
        let (controller, harness) = make()
        var firstGone = 0
        var secondGone = 0

        controller.show { firstGone += 1 }
        harness.scheduler.advance(by: 2.3)
        controller.show { secondGone += 1 }
        harness.panel.finishFades()
        #expect(firstGone == 0)
        #expect(secondGone == 0)

        harness.scheduler.advance(by: 2.3)
        harness.panel.finishFades()
        #expect(firstGone == 0)
        #expect(secondGone == 1)
    }

    // MARK: A second notice

    @Test("a notice that comes while another is on starts the time over")
    func startsOver() {
        let (controller, harness) = make()
        controller.show()
        harness.scheduler.advance(by: 2.0)

        controller.show()
        // The first one would have begun to fade out at 2.25; that is not now.
        harness.scheduler.advance(by: 0.3)
        #expect(!harness.panel.calls.contains(fadeOut))

        harness.scheduler.advance(by: 2.0)
        #expect(harness.panel.calls.contains(fadeOut))
        #expect(harness.scheduler.pending == 0)
    }

    @Test("a notice that comes while another is on leaves only its own end to wait for")
    func oneEndWaits() {
        let (controller, harness) = make()

        controller.show()
        controller.show()

        #expect(harness.scheduler.pending == 1)
    }

    @Test("a wait that could not be stopped in time does not take a newer notice off either")
    func oldWaitDoesNotTakeTheNewOne() {
        let panel = FakeLaunchNoticePanel()
        let scheduler = UncancellableScheduler()
        let controller = LaunchNoticeController(
            panel: panel, scheduler: scheduler, text: { "SnapFlare is running" },
            displays: { [Self.main] }, mouse: { CGPoint(x: 100, y: 100) },
            reduceMotion: { false }, announce: { _ in })

        controller.show()
        controller.show()
        scheduler.runAll()

        // Both waits ran; only the newer one's end may act: one fade out, not two.
        #expect(panel.calls.filter { $0 == fadeOut }.count == 1)
    }

    @Test("the end of an old fade out does not take a newer notice off the screen")
    func oldFadeDoesNotTakeTheNewOne() {
        let (controller, harness) = make()
        controller.show()
        harness.scheduler.advance(by: 2.3)
        #expect(harness.panel.calls.last == fadeOut)

        controller.show()
        harness.panel.finishFades()

        #expect(harness.panel.orderOutCount == 0)
    }
}
