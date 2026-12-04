import CoreGraphics
import Testing

@testable import SnapFlare

/// A record of what the session did, in order, shared by all the stand-ins of a test.
@MainActor
private final class Log {
    var entries: [String] = []
    func add(_ entry: String) { entries.append(entry) }
}

@MainActor
private final class FakeSurface: SelectionSurface {
    let log: Log
    private(set) var updates: [[CGDirectDisplayID: SelectionScene]] = []
    /// What the overlays were told the choice is for, in order.
    private(set) var shown: [SelectionPurpose] = []
    private var onInput: (@MainActor (SelectionInput) -> Void)?

    init(log: Log) { self.log = log }

    func present(onInput: @escaping @MainActor (SelectionInput) -> Void) {
        log.add("present")
        self.onInput = onInput
    }

    func update(_ scenes: [CGDirectDisplayID: SelectionScene]) {
        log.add("update")
        updates.append(scenes)
    }

    func show(purpose: SelectionPurpose) {
        log.add("show(\(purpose))")
        shown.append(purpose)
    }

    func dismiss() {
        log.add("dismiss")
    }

    /// What the mouse does on the overlay.
    func send(_ input: SelectionInput) {
        onInput?(input)
    }
}

/// Everything the session depends on, as stand-ins that write into one log.
@MainActor
private final class Harness {
    static let ownPID: pid_t = 900
    static let main = FrozenDisplay(
        info: DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1470, height: 956)),
        shot: Shot(image: TestImages.redBlue(width: 2, height: 2), scale: 2))

    let log = Log()
    let surface: FakeSurface
    let session: SelectionSession
    private(set) var outcomes: [SelectionOutcome] = []

    /// The app that is in front. Tests change it to play what the user does.
    var frontmost: pid_t?
    private var escapeHandler: (@MainActor () -> Void)?
    private var switchHandler: (@MainActor () -> Void)?
    private var triggerHandler: (@MainActor () -> Void)?
    /// How long each wait of the hover timer was for, in the order they were started.
    private(set) var hoverStarts: [Duration] = []
    private(set) var hoverCancels = 0
    /// What the hover timer fires when its wait is over; nil when no wait is going on.
    private var hoverHandler: (@MainActor () -> Void)?
    /// What every wait that was started fires, in the order they were started, whether or not
    /// the wait was cancelled or replaced since: a real timer can fire a moment after that.
    private var startedHovers: [@MainActor () -> Void] = []

    /// - Parameters:
    ///   - canSwitch: Whether the session is given a switch key, which the harness stands in for.
    ///   - switchAccepted: Whether that key says the system accepted it.
    init(
        mode: SelectionModel.Mode, candidates: [WindowCandidate] = [], frontmost: pid_t? = 500,
        escapeAccepted: Bool = true, mouse: CGPoint = CGPoint(x: 200, y: 200),
        purpose: SelectionPurpose = .screenshot, canSwitch: Bool = false,
        switchAccepted: Bool = true
    ) {
        let log = log
        let surface = FakeSurface(log: log)
        self.surface = surface
        self.frontmost = frontmost
        // The stand-ins need the harness, which does not exist yet: reach it through a box.
        let box = Box()
        session = SelectionSession(
            mode: mode, displays: [Self.main], candidates: candidates, surface: surface,
            escape: EscapeKey(
                start: { handler in
                    log.add("escape.start")
                    box.harness?.escapeHandler = handler
                    return escapeAccepted
                },
                stop: { log.add("escape.stop") }),
            focus: SelectionFocus(
                ownPID: Self.ownPID,
                frontmostPID: {
                    log.add("frontmost")
                    return box.harness?.frontmost
                },
                activateSelf: {
                    log.add("activateSelf")
                    box.harness?.frontmost = Self.ownPID
                },
                activate: { pid in
                    log.add("activate(\(pid))")
                    box.harness?.frontmost = pid
                }),
            triggers: SelectionTriggers(
                start: { handler in
                    log.add("triggers.start")
                    box.harness?.triggerHandler = handler
                },
                stop: { log.add("triggers.stop") }),
            hoverTimer: HoverTimer(
                start: { delay, handler in
                    box.harness?.hoverStarts.append(delay)
                    box.harness?.hoverHandler = handler
                    box.harness?.startedHovers.append(handler)
                },
                cancel: {
                    box.harness?.hoverCancels += 1
                    box.harness?.hoverHandler = nil
                }),
            purpose: purpose,
            switchKey: canSwitch
                ? SwitchKey(
                    start: { handler in
                        log.add("switch.start")
                        box.harness?.switchHandler = handler
                        return switchAccepted
                    },
                    stop: { log.add("switch.stop") })
                : nil,
            mouseLocation: { mouse })
        box.harness = self
    }

    private final class Box {
        weak var harness: Harness?
    }

    /// Starts the session. The log gets a "finish" entry at the moment the outcome is reported, so
    /// that a test can tell what had been put back by then.
    func start() {
        session.start { [self] in
            log.add("finish")
            outcomes.append($0)
        }
    }

    func pressEscape() { escapeHandler?() }
    func pressSwitch() { switchHandler?() }
    func fireTrigger() { triggerHandler?() }

    /// The wait of the hover timer is over. A wait fires once.
    func fireHover() {
        let handler = hoverHandler
        hoverHandler = nil
        handler?()
    }

    /// The `index`th wait that was started fires, although it was cancelled or replaced since.
    /// Returns whether there was such a wait: a test that expects one says so, and fails when the
    /// session did not start it, instead of crashing the whole run.
    func fireStartedHover(_ index: Int) -> Bool {
        guard startedHovers.indices.contains(index) else { return false }
        startedHovers[index]()
        return true
    }

    /// Whether a wait of the hover timer is going on.
    var isWaitingToHover: Bool { hoverHandler != nil }

    /// A drag from (100, 100) to (300, 250) in region mode, up to but not including the release.
    func dragRegion() {
        surface.send(.mouseDown(CGPoint(x: 100, y: 100)))
        surface.send(.mouseDragged(CGPoint(x: 300, y: 250)))
    }
}

@MainActor
@Suite("SelectionSession")
struct SelectionSessionTests {
    private let window = WindowCandidate(
        windowID: 1, ownerPID: 500, appName: "Finder",
        frame: CGRect(x: 100, y: 100, width: 400, height: 300))

    // MARK: - Start

    @Test("a region session shows the overlays, takes the front, and starts to listen")
    func regionStart() {
        let harness = Harness(mode: .region)
        harness.start()

        #expect(
            harness.log.entries == [
                "frontmost", "present", "update", "activateSelf", "escape.start",
                "triggers.start",
            ])
    }

    @Test("a window session does the same except that it never touches the front")
    func windowStart() {
        let harness = Harness(mode: .window)
        harness.start()

        #expect(
            harness.log.entries == [
                "present", "update", "escape.start", "triggers.start",
            ])
    }

    @Test("a region session starts with nothing selected")
    func regionStartsDimmed() {
        let harness = Harness(mode: .region)
        harness.start()
        #expect(harness.surface.updates == [[1: SelectionScene()]])
    }

    @Test("a window session highlights the window under the mouse from the first picture")
    func windowStartsHighlighting() throws {
        let harness = Harness(mode: .window, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        let first = try #require(harness.surface.updates.first)
        #expect(first[1]?.highlight?.rect == window.frame)
    }

    @Test("starting a session twice does nothing the second time")
    func startTwice() {
        let harness = Harness(mode: .region)
        harness.start()
        let entries = harness.log.entries
        harness.start()
        #expect(harness.log.entries == entries)
    }

    // MARK: - Mouse

    @Test("what the mouse changes is drawn, and what it does not change is not drawn again")
    func inputsAreDrawn() throws {
        let harness = Harness(mode: .region)
        harness.start()

        // The press alone selects nothing, so there is nothing new to draw.
        harness.surface.send(.mouseDown(CGPoint(x: 100, y: 100)))
        #expect(harness.surface.updates.count == 1)

        harness.surface.send(.mouseDragged(CGPoint(x: 300, y: 250)))
        #expect(harness.surface.updates.count == 2)
        let last = try #require(harness.surface.updates.last)
        #expect(last[1]?.highlight?.rect == CGRect(x: 100, y: 100, width: 200, height: 150))

        // The same position again.
        harness.surface.send(.mouseDragged(CGPoint(x: 300, y: 250)))
        #expect(harness.surface.updates.count == 2)
        #expect(harness.outcomes.isEmpty)
    }

    @Test("letting go of a selection ends the session with it")
    func regionCompletes() {
        let harness = Harness(mode: .region)
        harness.start()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(
            harness.outcomes == [
                .region(
                    display: Harness.main.info,
                    rect: CGRect(x: 100, y: 100, width: 200, height: 150))
            ])
    }

    @Test("a mistouch clears the selection and the session goes on")
    func regionMistouch() throws {
        let harness = Harness(mode: .region)
        harness.start()
        harness.surface.send(.mouseDown(CGPoint(x: 100, y: 100)))

        harness.surface.send(.mouseUp(CGPoint(x: 100, y: 100)))

        #expect(harness.outcomes.isEmpty)
        #expect(!harness.log.entries.contains("dismiss"))
        #expect(try #require(harness.surface.updates.last)[1] == SelectionScene())

        // Ready for the next drag.
        harness.dragRegion()
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))
        #expect(harness.outcomes.count == 1)
    }

    @Test("a click on a window ends a window session with that window")
    func windowCompletes() {
        let harness = Harness(mode: .window, candidates: [window])
        harness.start()

        harness.surface.send(.mouseDown(CGPoint(x: 200, y: 200)))
        harness.surface.send(.mouseUp(CGPoint(x: 200, y: 200)))

        #expect(harness.outcomes == [.window(window)])
    }

    @Test("a click where there is no window changes nothing")
    func windowClickOnNothing() {
        let harness = Harness(mode: .window, candidates: [window])
        harness.start()

        harness.surface.send(.mouseDown(CGPoint(x: 900, y: 800)))
        harness.surface.send(.mouseUp(CGPoint(x: 900, y: 800)))

        #expect(harness.outcomes.isEmpty)
        #expect(!harness.log.entries.contains("dismiss"))
    }

    // MARK: - Ending

    @Test(
        "completing stops listening, takes the overlays away, gives the front back, and only then reports"
    )
    func regionEndOrder() {
        let harness = Harness(mode: .region, frontmost: 500)
        harness.start()
        harness.dragRegion()
        let before = harness.log.entries.count

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
    }

    @Test("cancelling gives the front back too, before it reports")
    func regionCancelGivesTheFrontBack() {
        let harness = Harness(mode: .region, frontmost: 500)
        harness.start()
        let before = harness.log.entries.count

        harness.pressEscape()

        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
        #expect(harness.outcomes == [.cancelled])
    }

    @Test(
        "Esc, a right click and a trigger each cancel", arguments: ["escape", "right", "trigger"])
    func cancels(how: String) {
        let harness = Harness(mode: .region)
        harness.start()
        harness.dragRegion()

        switch how {
        case "escape": harness.pressEscape()
        case "right": harness.surface.send(.rightMouseDown)
        default: harness.fireTrigger()
        }

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries.filter { $0 == "dismiss" }.count == 1)
        #expect(harness.log.entries.filter { $0 == "escape.stop" }.count == 1)
        #expect(harness.log.entries.filter { $0 == "triggers.stop" }.count == 1)
    }

    @Test("a window session is cancelled the same ways")
    func windowCancels() {
        let cancels: [(Harness) -> Void] = [
            { $0.pressEscape() }, { $0.surface.send(.rightMouseDown) }, { $0.fireTrigger() },
        ]
        for cancel in cancels {
            let harness = Harness(mode: .window, candidates: [window])
            harness.start()
            cancel(harness)
            #expect(harness.outcomes == [.cancelled])
        }
    }

    @Test("a session that is cancelled again and again is cancelled once")
    func cancelOnce() {
        let harness = Harness(mode: .region)
        harness.start()

        harness.pressEscape()
        harness.pressEscape()
        harness.fireTrigger()
        harness.fireTrigger()
        harness.surface.send(.rightMouseDown)

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries.filter { $0 == "dismiss" }.count == 1)
        #expect(harness.log.entries.filter { $0 == "activate(500)" }.count == 1)
    }

    @Test("once the session is over, the mouse is ignored")
    func inputAfterTheEnd() {
        let harness = Harness(mode: .region)
        harness.start()
        harness.pressEscape()
        let entries = harness.log.entries

        harness.dragRegion()
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries == entries)
    }

    @Test("a cancel after the selection was completed does not report a second outcome")
    func cancelAfterCompleting() {
        let harness = Harness(mode: .region)
        harness.start()
        harness.dragRegion()
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        harness.pressEscape()
        harness.fireTrigger()

        #expect(harness.outcomes.count == 1)
        #expect(harness.outcomes != [.cancelled])
    }

    // MARK: - Focus

    @Test("the front is given back only while this app still has it")
    func frontIsNotTakenBackFromAnotherApp() {
        let harness = Harness(mode: .region, frontmost: 500)
        harness.start()
        // The user switched to another app, which is also why the session ends.
        harness.frontmost = 700

        harness.fireTrigger()

        #expect(!harness.log.entries.contains { $0.hasPrefix("activate(") })
        #expect(harness.frontmost == 700)
    }

    @Test("with no other app in front at the start there is nothing to give back")
    func noAppToGiveTheFrontBackTo() {
        let harness = Harness(mode: .region, frontmost: Harness.ownPID)
        harness.start()

        harness.pressEscape()

        #expect(!harness.log.entries.contains { $0.hasPrefix("activate(") })
    }

    @Test("with no app in front at all there is nothing to give back")
    func noFrontAtAll() {
        let harness = Harness(mode: .region, frontmost: nil)
        harness.start()
        harness.pressEscape()
        #expect(!harness.log.entries.contains { $0.hasPrefix("activate(") })
    }

    @Test("a window session never touches the front")
    func windowNeverTouchesTheFront() {
        let harness = Harness(mode: .window, candidates: [window])
        harness.start()
        harness.surface.send(.mouseDown(CGPoint(x: 200, y: 200)))
        harness.surface.send(.mouseUp(CGPoint(x: 200, y: 200)))

        #expect(harness.outcomes == [.window(window)])
        #expect(!harness.log.entries.contains("activateSelf"))
        #expect(!harness.log.entries.contains { $0.hasPrefix("activate(") })
    }

    // MARK: - Esc

    @Test("an Esc key that could not be registered does not stop the session")
    func escapeRefused() {
        let harness = Harness(mode: .region, escapeAccepted: false)
        harness.start()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes.count == 1)
        // It is let go in any case, whether or not it had been taken.
        #expect(harness.log.entries.contains("escape.stop"))
    }

    @Test("an Esc key that could not be registered leaves the right click to cancel")
    func escapeRefusedRightClick() {
        let harness = Harness(mode: .window, escapeAccepted: false)
        harness.start()
        harness.surface.send(.rightMouseDown)
        #expect(harness.outcomes == [.cancelled])
    }

    // MARK: - Switching

    private let area = CGRect(x: 100, y: 100, width: 200, height: 150)

    @Test("a session that can be switched takes the switch key after Esc and before the triggers")
    func switchKeyStarts() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()

        #expect(
            harness.log.entries == [
                "frontmost", "present", "update", "activateSelf", "escape.start", "switch.start",
                "triggers.start",
            ])
    }

    @Test("a session that cannot be switched never touches a switch key")
    func noSwitchKeyWhenItCannotSwitch() {
        let harness = Harness(mode: .region)
        harness.start()
        harness.pressSwitch()
        harness.dragRegion()
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(!harness.log.entries.contains("switch.start"))
        #expect(!harness.log.entries.contains("switch.stop"))
        #expect(harness.surface.shown.isEmpty)
        #expect(harness.outcomes == [.region(display: Harness.main.info, rect: area)])
    }

    @Test("the switch key goes from a screenshot to a scrolling capture and back, on every overlay")
    func switchKeySwitches() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()

        harness.pressSwitch()
        #expect(harness.surface.shown == [.scrollingCapture])

        harness.pressSwitch()
        #expect(harness.surface.shown == [.scrollingCapture, .screenshot])
        #expect(harness.outcomes.isEmpty)
    }

    @Test("a switch draws no scene: the overlays are only told what the choice is for")
    func switchDrawsNoScene() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        let drawn = harness.surface.updates.count

        harness.pressSwitch()

        #expect(harness.surface.updates.count == drawn)
        #expect(harness.log.entries.last == "show(scrollingCapture)")
    }

    @Test("the switch key does nothing while the mouse is down")
    func switchKeyIsIgnoredDuringTheDrag() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        harness.dragRegion()

        harness.pressSwitch()

        #expect(harness.surface.shown.isEmpty)
        // The press is not made up for afterwards.
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))
        #expect(harness.outcomes == [.region(display: Harness.main.info, rect: area)])
    }

    @Test("a session that was switched to scrolling completes with the area of a scrolling capture")
    func switchedSessionCompletesAsScrolling() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        harness.pressSwitch()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.scrollRegion(display: Harness.main.info, rect: area)])
    }

    @Test("a switch back before the drag completes the drag as a screenshot again")
    func switchedBackCompletesAsAScreenshot() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        harness.pressSwitch()
        harness.pressSwitch()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.region(display: Harness.main.info, rect: area)])
    }

    @Test("a session that starts as a scrolling capture completes as one, and can be switched away")
    func startsScrolling() {
        let harness = Harness(mode: .region, purpose: .scrollingCapture, canSwitch: true)
        harness.start()
        harness.pressSwitch()
        #expect(harness.surface.shown == [.screenshot])
        harness.pressSwitch()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.scrollRegion(display: Harness.main.info, rect: area)])
    }

    @Test("a scrolling session that cannot be switched stays one")
    func scrollingStaysScrolling() {
        let harness = Harness(mode: .region, purpose: .scrollingCapture)
        harness.start()
        harness.pressSwitch()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.scrollRegion(display: Harness.main.info, rect: area)])
    }

    @Test(
        "however the session ends the switch key is let go, once, after Esc and before the overlays go",
        arguments: ["complete", "escape", "right", "trigger"])
    func switchKeyIsLetGo(how: String) {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        harness.dragRegion()
        let before = harness.log.entries.count

        switch how {
        case "complete": harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))
        case "escape": harness.pressEscape()
        case "right": harness.surface.send(.rightMouseDown)
        default: harness.fireTrigger()
        }

        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "switch.stop", "dismiss", "frontmost",
                "activate(500)", "finish",
            ])
    }

    @Test("a session that is ended again and again lets the switch key go once")
    func switchKeyIsLetGoOnce() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()

        harness.pressEscape()
        harness.pressEscape()
        harness.fireTrigger()
        harness.surface.send(.rightMouseDown)

        #expect(harness.log.entries.filter { $0 == "switch.stop" }.count == 1)
    }

    @Test("a press of the switch key that comes after the end changes nothing")
    func switchAfterTheEnd() {
        let harness = Harness(mode: .region, canSwitch: true)
        harness.start()
        harness.pressEscape()
        let entries = harness.log.entries

        harness.pressSwitch()

        #expect(harness.log.entries == entries)
        #expect(harness.surface.shown.isEmpty)
    }

    @Test("a switch key that the system refused does not stop the session")
    func switchKeyRefused() {
        let harness = Harness(mode: .region, canSwitch: true, switchAccepted: false)
        harness.start()
        harness.dragRegion()

        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))

        #expect(harness.outcomes == [.region(display: Harness.main.info, rect: area)])
        // It is let go in any case, whether or not it had been taken.
        #expect(harness.log.entries.contains("switch.stop"))
    }

    @Test("a window session never takes the switch key, even when it is given one")
    func windowSessionDoesNotTakeTheSwitchKey() {
        let harness = Harness(mode: .window, candidates: [window], canSwitch: true)
        harness.start()
        harness.pressSwitch()

        harness.surface.send(.mouseDown(CGPoint(x: 200, y: 200)))
        harness.surface.send(.mouseUp(CGPoint(x: 200, y: 200)))

        #expect(!harness.log.entries.contains("switch.start"))
        #expect(!harness.log.entries.contains("switch.stop"))
        #expect(harness.surface.shown.isEmpty)
        #expect(harness.outcomes == [.window(window)])
    }

    // MARK: - A window in a region session

    private let other = WindowCandidate(
        windowID: 2, ownerPID: 600, appName: "Safari",
        frame: CGRect(x: 600, y: 100, width: 300, height: 200))

    /// Where the mouse goes to be on `window` a little way from where it was at the start
    /// (200, 200): far enough to have moved, and so to rest.
    private let onTheWindow = CGPoint(x: 240, y: 230)

    @Test("a region session with the mouse on a window does not wait: the mouse has not moved")
    func regionStartsWithoutAWait() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        #expect(harness.hoverStarts.isEmpty)
        #expect(!harness.isWaitingToHover)
        #expect(harness.surface.updates == [[1: SelectionScene()]])
    }

    @Test("a mouse that moves onto a window and rests there half a second highlights it")
    func regionHighlightsAfterTheRest() throws {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        harness.surface.send(.mouseMoved(onTheWindow))

        #expect(harness.hoverStarts == [.milliseconds(500)])
        #expect(harness.surface.updates == [[1: SelectionScene()]])

        harness.fireHover()

        #expect(harness.surface.updates.count == 2)
        let last = try #require(harness.surface.updates.last)
        #expect(last[1]?.highlight?.kind == .window)
        #expect(last[1]?.highlight?.rect == window.frame)
        #expect(!harness.isWaitingToHover)
    }

    @Test("a mouse that stays within the rest radius of where the session began waits for nothing")
    func shakeStartsNoWait() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        harness.surface.send(.mouseMoved(CGPoint(x: 202, y: 201)))
        harness.surface.send(.mouseMoved(CGPoint(x: 203, y: 202)))

        #expect(harness.hoverStarts.isEmpty)
        #expect(!harness.isWaitingToHover)
    }

    @Test("the wait goes on while the mouse rests, and is not started over by a shake")
    func hoverWaitIsNotRestartedAtRest() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 900, y: 800))
        harness.start()
        #expect(harness.hoverStarts.isEmpty)

        harness.surface.send(.mouseMoved(onTheWindow))
        harness.surface.send(.mouseMoved(CGPoint(x: 242, y: 231)))
        harness.surface.send(.mouseMoved(CGPoint(x: 243, y: 232)))

        #expect(harness.hoverStarts == [.milliseconds(500)])
        #expect(harness.hoverCancels == 0)
        #expect(harness.isWaitingToHover)
    }

    @Test("a mouse that moves on starts the wait over, and the wait before it does nothing")
    func movingOnStartsTheWaitOver() throws {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))

        harness.surface.send(.mouseMoved(CGPoint(x: 300, y: 250)))

        #expect(harness.hoverStarts == [.milliseconds(500), .milliseconds(500)])
        let drawn = harness.surface.updates.count
        #expect(harness.fireStartedHover(0))
        #expect(harness.surface.updates.count == drawn)
        // The wait that is going on is not cut short, and does its work.
        #expect(harness.isWaitingToHover)
        harness.fireHover()
        #expect(try #require(harness.surface.updates.last)[1]?.highlight?.rect == window.frame)
    }

    @Test("another window starts the wait over, and the desktop ends it")
    func hoverWaitFollowsTheWindow() {
        let harness = Harness(
            mode: .region, candidates: [window, other], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        harness.surface.send(.mouseMoved(CGPoint(x: 700, y: 200)))
        #expect(harness.hoverStarts.count == 1)

        harness.surface.send(.mouseMoved(CGPoint(x: 1200, y: 800)))
        #expect(harness.hoverCancels == 1)
        #expect(!harness.isWaitingToHover)

        harness.surface.send(.mouseMoved(CGPoint(x: 200, y: 200)))
        #expect(harness.hoverStarts.count == 2)
        #expect(harness.isWaitingToHover)
    }

    @Test("the highlight goes the moment the mouse moves on, over the same window too")
    func highlightGoesWhenTheMouseMovesOn() throws {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.fireHover()
        let lit = try #require(harness.surface.updates.last)
        #expect(lit[1]?.highlight != nil)

        // A shake of the hand leaves it.
        harness.surface.send(.mouseMoved(CGPoint(x: 242, y: 231)))
        #expect(try #require(harness.surface.updates.last) == lit)
        #expect(!harness.isWaitingToHover)

        harness.surface.send(.mouseMoved(CGPoint(x: 300, y: 250)))

        #expect(try #require(harness.surface.updates.last)[1] == SelectionScene())
        #expect(harness.isWaitingToHover)

        harness.surface.send(.mouseMoved(CGPoint(x: 900, y: 800)))

        #expect(!harness.isWaitingToHover)
    }

    @Test("a wait that fires after the mouse left the window highlights nothing")
    func staleWaitHighlightsNothing() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.surface.send(.mouseMoved(CGPoint(x: 900, y: 800)))
        let drawn = harness.surface.updates.count

        #expect(harness.fireStartedHover(0))

        #expect(harness.surface.updates.count == drawn)
    }

    @Test("a wait for another window than the one under the mouse now highlights nothing")
    func staleWaitOfAnotherWindow() throws {
        let harness = Harness(
            mode: .region, candidates: [window, other], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.surface.send(.mouseMoved(CGPoint(x: 700, y: 200)))
        let drawn = harness.surface.updates.count

        #expect(harness.fireStartedHover(0))

        #expect(harness.surface.updates.count == drawn)
        // The wait that is going on is not cut short, and does its work.
        #expect(harness.isWaitingToHover)
        harness.fireHover()
        #expect(try #require(harness.surface.updates.last)[1]?.highlight?.rect == other.frame)
    }

    @Test("pressing the mouse ends the wait, and a wait that fires after it changes nothing")
    func pressEndsTheWait() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        #expect(harness.isWaitingToHover)

        harness.surface.send(.mouseDown(onTheWindow))

        #expect(!harness.isWaitingToHover)
        #expect(harness.hoverCancels == 1)
        let drawn = harness.surface.updates.count
        #expect(harness.fireStartedHover(0))
        #expect(harness.surface.updates.count == drawn)
    }

    @Test("a click on a window ends a region session with it, and puts everything back as before")
    func clickOnAWindowEndsTheSession() {
        let harness = Harness(
            mode: .region, candidates: [window], frontmost: 500, mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.fireHover()
        let before = harness.log.entries.count

        harness.surface.send(.mouseDown(onTheWindow))
        harness.surface.send(.mouseUp(onTheWindow))

        #expect(harness.outcomes == [.window(window)])
        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
    }

    @Test("a click before the delay is over picks nothing, and the window waits again")
    func clickBeforeTheDelay() throws {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))

        harness.surface.send(.mouseDown(onTheWindow))
        harness.surface.send(.mouseUp(onTheWindow))

        #expect(harness.outcomes.isEmpty)
        #expect(harness.isWaitingToHover)
        harness.fireHover()
        #expect(try #require(harness.surface.updates.last)[1]?.highlight?.rect == window.frame)
    }

    @Test("a click with no highlight and no move before it picks nothing either")
    func clickWithoutAnyMove() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()

        harness.surface.send(.mouseDown(CGPoint(x: 200, y: 200)))
        harness.surface.send(.mouseUp(CGPoint(x: 200, y: 200)))

        #expect(harness.outcomes.isEmpty)
        #expect(harness.isWaitingToHover)
    }

    @Test("a drag that begins on the highlighted window selects a region and takes the highlight")
    func dragFromTheHighlightedWindow() throws {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.fireHover()
        let lit = try #require(harness.surface.updates.last)

        harness.surface.send(.mouseDown(onTheWindow))
        harness.surface.send(.mouseDragged(CGPoint(x: 242, y: 231)))
        #expect(try #require(harness.surface.updates.last) == lit)

        harness.surface.send(.mouseDragged(CGPoint(x: 300, y: 250)))
        let dragged = try #require(harness.surface.updates.last)
        #expect(dragged[1]?.highlight?.kind == .region)

        harness.surface.send(.mouseUp(CGPoint(x: 400, y: 300)))
        #expect(
            harness.outcomes == [
                .region(
                    display: Harness.main.info,
                    rect: CGRect(x: 240, y: 230, width: 160, height: 70))
            ])
    }

    @Test(
        "however the session ends, the wait that is going on is cancelled",
        arguments: ["escape", "right", "trigger"])
    func endingCancelsTheWait(how: String) {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        #expect(harness.isWaitingToHover)

        switch how {
        case "escape": harness.pressEscape()
        case "right": harness.surface.send(.rightMouseDown)
        default: harness.fireTrigger()
        }

        #expect(!harness.isWaitingToHover)
        #expect(harness.hoverCancels == 1)
    }

    @Test("a wait that fires after the session ended changes nothing")
    func waitAfterTheEnd() {
        let harness = Harness(mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.pressEscape()
        let entries = harness.log.entries
        let drawn = harness.surface.updates.count

        #expect(harness.fireStartedHover(0))

        #expect(harness.log.entries == entries)
        #expect(harness.surface.updates.count == drawn)
    }

    @Test("switching to a scrolling capture takes the highlight away, switching back waits again")
    func switchingHandlesTheHighlight() throws {
        let harness = Harness(
            mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200), canSwitch: true)
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        harness.fireHover()

        harness.pressSwitch()

        #expect(harness.surface.shown == [.scrollingCapture])
        #expect(try #require(harness.surface.updates.last) == [1: SelectionScene()])
        #expect(!harness.isWaitingToHover)

        harness.pressSwitch()

        #expect(harness.surface.shown == [.scrollingCapture, .screenshot])
        #expect(harness.isWaitingToHover)
        #expect(harness.hoverStarts.count == 2)
        harness.fireHover()
        #expect(try #require(harness.surface.updates.last)[1]?.highlight?.rect == window.frame)
    }

    @Test("switching to a scrolling capture ends the wait of a window that is not lit yet")
    func switchingEndsTheWait() {
        let harness = Harness(
            mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200), canSwitch: true)
        harness.start()
        harness.surface.send(.mouseMoved(onTheWindow))
        #expect(harness.isWaitingToHover)

        harness.pressSwitch()

        #expect(!harness.isWaitingToHover)
        #expect(harness.hoverCancels == 1)
        #expect(harness.fireStartedHover(0))
        #expect(harness.surface.updates.last == [1: SelectionScene()])
    }

    @Test("a switch before the mouse has moved waits for nothing: it has not moved since the start")
    func switchingBeforeAnyMoveWaitsForNothing() {
        let harness = Harness(
            mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200),
            purpose: .scrollingCapture, canSwitch: true)
        harness.start()

        harness.pressSwitch()

        #expect(harness.surface.shown == [.screenshot])
        #expect(harness.hoverStarts.isEmpty)
        #expect(!harness.isWaitingToHover)
    }

    @Test("only a region session for a screenshot with windows to pick from ever waits")
    func noWaitOutsideAScreenshot() {
        let scrolling = Harness(
            mode: .region, candidates: [window], mouse: CGPoint(x: 200, y: 200),
            purpose: .scrollingCapture)
        scrolling.start()
        scrolling.surface.send(.mouseMoved(CGPoint(x: 240, y: 230)))
        #expect(scrolling.hoverStarts.isEmpty)

        let windowSession = Harness(
            mode: .window, candidates: [window], mouse: CGPoint(x: 200, y: 200))
        windowSession.start()
        windowSession.surface.send(.mouseMoved(CGPoint(x: 240, y: 230)))
        #expect(windowSession.hoverStarts.isEmpty)

        let noWindows = Harness(mode: .region, mouse: CGPoint(x: 200, y: 200))
        noWindows.start()
        noWindows.surface.send(.mouseMoved(CGPoint(x: 240, y: 230)))
        #expect(noWindows.hoverStarts.isEmpty)
    }

    // MARK: - Async

    @Test("run returns the outcome of the session")
    func runReturnsTheOutcome() async {
        let harness = Harness(mode: .region)
        let outcome = await withCheckedContinuation { continuation in
            harness.session.start { continuation.resume(returning: $0) }
            harness.surface.send(.rightMouseDown)
        }
        #expect(outcome == .cancelled)
    }

    @Test("run suspends until the session is over")
    func runWaits() async {
        let harness = Harness(mode: .region)
        let task = Task { await harness.session.run() }
        // Let the task start the session.
        while !harness.log.entries.contains("triggers.start") { await Task.yield() }
        #expect(harness.outcomes.isEmpty)

        harness.surface.send(.rightMouseDown)

        #expect(await task.value == .cancelled)
    }
}
