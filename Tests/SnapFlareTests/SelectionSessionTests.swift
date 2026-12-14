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

    /// The editings of a selection that were begun, in order (F-014).
    private(set) var editings: [QuickEditController] = []

    func beginEditing(_ editing: QuickEditController) {
        log.add("beginEditing")
        editings.append(editing)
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
    /// The same display with a picture that is as large as it is, which the editing of a selection
    /// works on (F-014): its state is the size of the picture.
    static let whole = FrozenDisplay(
        info: main.info, shot: Shot(image: TestImages.redBlue(width: 2940, height: 1912), scale: 2))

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
        switchAccepted: Bool = true, display: FrozenDisplay = Harness.main,
        quickEdit: QuickEditPlan? = nil, otherDisplays: [FrozenDisplay] = []
    ) {
        let log = log
        let surface = FakeSurface(log: log)
        self.surface = surface
        self.frontmost = frontmost
        // The stand-ins need the harness, which does not exist yet: reach it through a box.
        let box = Box()
        session = SelectionSession(
            mode: mode, displays: [display] + otherDisplays, candidates: candidates,
            surface: surface,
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
            mouseLocation: { mouse }, quickEdit: quickEdit)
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

// MARK: - Editing in place

/// A session that lets the user edit the selection before it is taken (M10.5, F-014).
@MainActor
@Suite("SelectionSession, editing in place")
struct SelectionSessionEditingTests {
    private let selected = CGRect(x: 100, y: 100, width: 200, height: 150)
    private let window = WindowCandidate(
        windowID: 1, ownerPID: 500, appName: "Finder",
        frame: CGRect(x: 100, y: 100, width: 400, height: 300))

    private func plan(startsOn display: CGDirectDisplayID? = nil) -> QuickEditPlan {
        QuickEditPlan(memory: nil, visibleFrame: { _ in nil }, startsOn: display)
    }

    private func harness(
        mode: SelectionModel.Mode = .region, purpose: SelectionPurpose = .screenshot,
        canSwitch: Bool = false, plan: QuickEditPlan? = nil
    ) -> Harness {
        Harness(
            mode: mode, purpose: purpose, canSwitch: canSwitch, display: Harness.whole,
            quickEdit: plan ?? self.plan())
    }

    /// The selection is made: a drag, and the release.
    private func choose(_ harness: Harness) {
        harness.dragRegion()
        harness.surface.send(.mouseUp(CGPoint(x: 300, y: 250)))
    }

    @Test("a selection for a screenshot is not the end of the session: it is edited")
    func selectionIsEdited() throws {
        let harness = harness()
        harness.start()

        choose(harness)

        #expect(harness.outcomes.isEmpty)
        #expect(harness.surface.editings.count == 1)
        #expect(!harness.log.entries.contains("dismiss"))
        let editing = try #require(harness.surface.editings.first)
        // The selection is counted from the top of the display, as the picture is: it was 100
        // from the bottom and 150 high, on a display of 956.
        #expect(editing.region == CGRect(x: 100, y: 706, width: 200, height: 150))
        #expect(editing.display == Harness.whole.info)
    }

    @Test("without a plan the selection ends the session, as it always did")
    func withoutAPlan() {
        let harness = Harness(mode: .region, display: Harness.whole)
        harness.start()

        choose(harness)

        #expect(harness.surface.editings.isEmpty)
        #expect(harness.outcomes.count == 1)
    }

    @Test("what only the choosing needs stops: the switch key, and the mouse")
    func choosingStops() throws {
        let harness = harness(canSwitch: true)
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)
        let updates = harness.surface.updates.count

        #expect(harness.log.entries.contains("switch.stop"))
        // A press, a drag and a release that the overlay reports now are nobody's.
        harness.surface.send(.mouseDown(CGPoint(x: 500, y: 500)))
        harness.surface.send(.mouseDragged(CGPoint(x: 600, y: 600)))
        harness.surface.send(.mouseUp(CGPoint(x: 600, y: 600)))
        harness.surface.send(.mouseMoved(CGPoint(x: 10, y: 10)))
        harness.pressSwitch()

        #expect(harness.surface.updates.count == updates)
        #expect(harness.surface.shown.isEmpty)
        #expect(harness.outcomes.isEmpty)
        #expect(editing.region == CGRect(x: 100, y: 706, width: 200, height: 150))
    }

    @Test("the session goes on listening to Esc and the shortcut while the selection is edited")
    func stillListening() {
        let harness = harness()
        harness.start()
        choose(harness)

        #expect(!harness.log.entries.contains("escape.stop"))
        #expect(!harness.log.entries.contains("triggers.stop"))
    }

    @Test("✓ with nothing drawn ends the session with the region, as ever")
    func confirmedAsARegion() throws {
        let harness = harness()
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)
        let before = harness.log.entries.count

        editing.confirm()

        #expect(harness.outcomes == [.region(display: Harness.whole.info, rect: selected)])
        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
    }

    @Test("✓ with something drawn ends it with the annotations")
    func confirmedAsEdited() throws {
        let harness = harness()
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)
        // An arrow inside the selection, which is 100 to 300 across and 706 to 856 down.
        editing.pointerDown(at: CGPoint(x: 120, y: 730))
        editing.pointerDragged(to: CGPoint(x: 250, y: 820))
        editing.pointerUp(at: CGPoint(x: 250, y: 820))

        editing.confirm()

        guard case .edited(let display, let rect, let annotations)? = harness.outcomes.first else {
            Issue.record("not an edited outcome: \(harness.outcomes)")
            return
        }
        #expect(display == Harness.whole.info)
        #expect(rect == selected)
        #expect(annotations.count == 1)
        #expect(annotations[0].kind == .arrow)
    }

    @Test("✕ gives the screenshot up")
    func cancelledByTheButton() throws {
        let harness = harness()
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)

        editing.cancel()

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries.filter { $0 == "dismiss" }.count == 1)
    }

    @Test("Esc is the editing's: it puts a drag back before it gives anything up")
    func escapeGoesToTheEditing() throws {
        let harness = harness()
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)
        let original = editing.region
        editing.pointerDown(at: CGPoint(x: 300, y: 706))
        editing.pointerDragged(to: CGPoint(x: 400, y: 806))

        harness.pressEscape()

        #expect(harness.outcomes.isEmpty)
        #expect(editing.region == original)
        harness.pressEscape()
        #expect(harness.outcomes == [.cancelled])
    }

    @Test("the shortcut and a right click cancel, and the editing has nothing to say after")
    func cancelledFromOutside() throws {
        let harness = harness()
        harness.start()
        choose(harness)
        let editing = try #require(harness.surface.editings.first)

        harness.fireTrigger()
        editing.confirm()
        harness.pressEscape()

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries.filter { $0 == "dismiss" }.count == 1)
    }

    @Test("the area of a scrolling capture is not edited")
    func scrollRegionIsNotEdited() {
        let harness = harness(purpose: .scrollingCapture)
        harness.start()

        choose(harness)

        #expect(harness.surface.editings.isEmpty)
        #expect(
            harness.outcomes == [.scrollRegion(display: Harness.whole.info, rect: selected)])
    }

    @Test("a region session that is switched to a screenshot edits what it chooses")
    func switchedToAScreenshot() {
        let harness = harness(purpose: .scrollingCapture, canSwitch: true)
        harness.start()
        harness.pressSwitch()

        choose(harness)

        #expect(harness.surface.editings.count == 1)
    }

    // MARK: A window (M10.6)

    /// A window session over the whole display, with a plan, and the window under the mouse.
    private func windowHarness(
        candidates: [WindowCandidate]? = nil, mouse: CGPoint = CGPoint(x: 200, y: 200),
        frontmost: pid_t? = 500, otherDisplays: [FrozenDisplay] = []
    ) -> Harness {
        Harness(
            mode: .window, candidates: candidates ?? [window], frontmost: frontmost, mouse: mouse,
            display: Harness.whole, quickEdit: plan(), otherDisplays: otherDisplays)
    }

    /// The window under `point` is clicked.
    private func click(_ harness: Harness, at point: CGPoint = CGPoint(x: 200, y: 200)) {
        harness.surface.send(.mouseDown(point))
        harness.surface.send(.mouseUp(point))
    }

    @Test("a window that is clicked is edited, from its own frame, when there is a plan")
    func windowIsEdited() throws {
        let harness = windowHarness()
        harness.start()

        click(harness)

        #expect(harness.outcomes.isEmpty)
        let editing = try #require(harness.surface.editings.first)
        // 100 from the foot of a display of 956 and 300 high: 956 − 100 − 300 = 556 down.
        #expect(editing.region == CGRect(x: 100, y: 556, width: 400, height: 300))
        #expect(editing.display == Harness.whole.info)
        #expect(!harness.log.entries.contains("dismiss"))
    }

    @Test("without a plan a window that is clicked ends the session, as it always did")
    func windowWithoutAPlan() {
        let harness = Harness(
            mode: .window, candidates: [window], display: Harness.whole)
        harness.start()

        click(harness)

        #expect(harness.surface.editings.isEmpty)
        #expect(harness.outcomes == [.window(window)])
        // The front is not asked about, in either direction.
        #expect(!harness.log.entries.contains("frontmost"))
        #expect(!harness.log.entries.contains("activateSelf"))
    }

    @Test("once a window is edited its highlight gives way, on every display")
    func windowHighlightGivesWay() {
        let harness = windowHarness()
        harness.start()
        let highlighted = harness.surface.updates.last

        click(harness)

        // The scene that the click left was the highlight of the window; now nothing is lit
        // by the session, and the editing lights the selection itself.
        #expect(highlighted?[1]?.highlight?.kind == .window)
        #expect(harness.surface.updates.last?.isEmpty == true)
        harness.surface.send(.mouseMoved(CGPoint(x: 900, y: 800)))
        harness.surface.send(.mouseDown(CGPoint(x: 900, y: 800)))
        harness.surface.send(.mouseUp(CGPoint(x: 900, y: 800)))
        #expect(harness.outcomes.isEmpty)
        #expect(harness.surface.editings.count == 1)
    }

    @Test("a window session takes the front when it edits a window, and gives it back at the end")
    func windowSessionTakesTheFrontToEdit() throws {
        let harness = windowHarness()
        harness.start()

        // Choosing a window is as it was: the front is noted and left alone.
        #expect(
            harness.log.entries == [
                "frontmost", "present", "update", "escape.start", "triggers.start",
            ])

        click(harness)
        let editing = try #require(harness.surface.editings.first)
        let before = harness.log.entries.count

        // The front is taken as the editing begins, with the highlight taken off before that.
        #expect(
            Array(harness.log.entries.dropFirst(5)) == ["update", "activateSelf", "beginEditing"])
        editing.cancel()

        #expect(harness.outcomes == [.cancelled])
        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
    }

    @Test("a window that nothing was done to is the window, as it was before the editing")
    func untouchedWindowIsTheWindow() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)
        let before = harness.log.entries.count

        editing.confirm()

        #expect(harness.outcomes == [.window(window)])
        // The front is back before the outcome is told, so that the capture finds the windows of
        // the other apps as they were.
        #expect(
            Array(harness.log.entries.dropFirst(before)) == [
                "triggers.stop", "escape.stop", "dismiss", "frontmost", "activate(500)", "finish",
            ])
    }

    @Test("a window whose selection was moved away and put back is still the window")
    func putBackIsTheWindow() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)
        let original = editing.region

        // The bottom right corner of the window, out by 50 points and back.
        editing.pointerDown(at: CGPoint(x: 500, y: 856))
        editing.pointerDragged(to: CGPoint(x: 550, y: 906))
        editing.pointerUp(at: CGPoint(x: 550, y: 906))
        #expect(editing.region != original)
        editing.pointerDown(at: CGPoint(x: 550, y: 906))
        editing.pointerDragged(to: CGPoint(x: 500, y: 856))
        editing.pointerUp(at: CGPoint(x: 500, y: 856))
        editing.confirm()

        #expect(editing.region == original)
        #expect(harness.outcomes == [.window(window)])
    }

    @Test("a window whose selection was changed is the region that the selection is")
    func changedWindowIsARegion() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)

        editing.pointerDown(at: CGPoint(x: 500, y: 856))
        editing.pointerDragged(to: CGPoint(x: 550, y: 906))
        editing.pointerUp(at: CGPoint(x: 550, y: 906))
        editing.confirm()

        // 450 across and 350 high, from the left edge of the window, down to 50 from the foot.
        #expect(
            harness.outcomes == [
                .region(
                    display: Harness.whole.info,
                    rect: CGRect(x: 100, y: 50, width: 450, height: 350))
            ])
    }

    @Test("a window that was drawn on is the selection with its annotations")
    func drawnOnWindowIsEdited() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)

        // An arrow inside the window, which is 100 to 500 across and 556 to 856 down.
        editing.pointerDown(at: CGPoint(x: 120, y: 600))
        editing.pointerDragged(to: CGPoint(x: 250, y: 700))
        editing.pointerUp(at: CGPoint(x: 250, y: 700))
        editing.confirm()

        guard case .edited(let display, let rect, let annotations)? = harness.outcomes.first else {
            Issue.record("not an edited outcome: \(harness.outcomes)")
            return
        }
        #expect(display == Harness.whole.info)
        #expect(rect == window.frame)
        #expect(annotations.count == 1)
        #expect(annotations[0].kind == .arrow)
    }

    @Test("a drawing that was undone leaves the window as it was")
    func undoneDrawingIsTheWindow() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)
        editing.pointerDown(at: CGPoint(x: 120, y: 600))
        editing.pointerDragged(to: CGPoint(x: 250, y: 700))
        editing.pointerUp(at: CGPoint(x: 250, y: 700))
        editing.state.undo()

        editing.confirm()

        #expect(harness.outcomes == [.window(window)])
    }

    @Test("Esc gives a window up, and the front goes back, as with a region")
    func windowEscape() {
        let harness = windowHarness()
        harness.start()
        click(harness)

        harness.pressEscape()

        #expect(harness.outcomes == [.cancelled])
        #expect(harness.log.entries.contains("activate(500)"))
    }

    @Test("nothing is given back to the app that is in front already: this one")
    func windowEditedWhileThisAppIsInFront() throws {
        let harness = windowHarness(frontmost: Harness.ownPID)
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)

        editing.confirm()

        #expect(harness.outcomes == [.window(window)])
        #expect(harness.log.entries.filter { $0.hasPrefix("activate(") }.isEmpty)
    }

    @Test("an app that the user moved on to is not given the front back from")
    func windowEditedWhileTheUserMovedOn() throws {
        let harness = windowHarness()
        harness.start()
        click(harness)
        let editing = try #require(harness.surface.editings.first)
        harness.frontmost = 700

        editing.confirm()

        #expect(harness.outcomes == [.window(window)])
        #expect(harness.log.entries.filter { $0.hasPrefix("activate(") }.isEmpty)
    }

    @Test("a window on two displays is edited on the one that has more of it, the other is dark")
    func windowOnTwoDisplays() throws {
        // A display of 1000 × 700 points to the right of the main one, with 500 points of a
        // window that is 800 wide on it, and 300 on the main one.
        let second = FrozenDisplay(
            info: DisplayInfo(id: 2, frame: CGRect(x: 1470, y: 0, width: 1000, height: 700)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2))
        let wide = WindowCandidate(
            windowID: 2, ownerPID: 500, appName: "Finder",
            frame: CGRect(x: 1170, y: 100, width: 800, height: 200))
        let harness = windowHarness(
            candidates: [wide], mouse: CGPoint(x: 1300, y: 150), otherDisplays: [second])
        harness.start()

        click(harness, at: CGPoint(x: 1300, y: 150))

        let editing = try #require(harness.surface.editings.first)
        #expect(editing.display.id == 2)
        // 700 − 100 − 200 = 400 down, from the left edge of the second display.
        #expect(editing.region == CGRect(x: 0, y: 400, width: 500, height: 200))
        #expect(harness.surface.updates.last?.isEmpty == true)

        editing.confirm()

        // Nothing was done to it: the window is the whole of it, on both displays.
        #expect(harness.outcomes == [.window(wide)])
    }

    @Test("a window of which only a sliver is on a display is not edited: it is the window")
    func sliverOfAWindowIsNotEdited() {
        let sliver = WindowCandidate(
            windowID: 3, ownerPID: 500, appName: "Finder",
            frame: CGRect(x: 1469, y: 100, width: 400, height: 300))
        let harness = windowHarness(candidates: [sliver], mouse: CGPoint(x: 1469.5, y: 200))
        harness.start()

        click(harness, at: CGPoint(x: 1469.5, y: 200))

        #expect(harness.surface.editings.isEmpty)
        #expect(harness.outcomes == [.window(sliver)])
        // The front was never taken, so there is nothing to give back.
        #expect(!harness.log.entries.contains("activateSelf"))
        #expect(harness.log.entries.filter { $0.hasPrefix("activate(") }.isEmpty)
    }

    @Test("a window that is highlighted in a region session and clicked is edited as well")
    func regionSessionWindowIsEdited() throws {
        let harness = Harness(
            mode: .region, candidates: [window], mouse: CGPoint(x: 900, y: 800),
            display: Harness.whole, quickEdit: plan())
        harness.start()
        harness.surface.send(.mouseMoved(CGPoint(x: 200, y: 200)))
        harness.fireHover()

        click(harness)

        let editing = try #require(harness.surface.editings.first)
        #expect(editing.region == CGRect(x: 100, y: 556, width: 400, height: 300))
        // This session took the front at its start, so it does not ask for it again.
        #expect(harness.log.entries.filter { $0 == "activateSelf" }.count == 1)

        editing.confirm()

        #expect(harness.outcomes == [.window(window)])
        #expect(harness.log.entries.filter { $0 == "activate(500)" }.count == 1)
    }

    @Test(
        "a plan that names a display starts with the whole display selected, and shows no choosing")
    func startsOnADisplay() throws {
        let harness = harness(plan: plan(startsOn: 1))

        harness.start()

        let editing = try #require(harness.surface.editings.first)
        #expect(editing.region == CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(harness.outcomes.isEmpty)
        // Present, then the editing at once: not a picture of everything dimmed in between.
        #expect(
            harness.log.entries == [
                "frontmost", "present", "beginEditing", "activateSelf", "escape.start",
                "triggers.start",
            ])
    }

    @Test("a selection made on the second display is edited on that display")
    func editedOnTheDisplayOfTheSelection() throws {
        // A display of 1000 × 700 points to the right of the main one.
        let second = FrozenDisplay(
            info: DisplayInfo(id: 2, frame: CGRect(x: 1470, y: 0, width: 1000, height: 700)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2))
        let harness = Harness(
            mode: .region, display: Harness.whole, quickEdit: plan(), otherDisplays: [second])
        harness.start()

        harness.surface.send(.mouseDown(CGPoint(x: 1600, y: 100)))
        harness.surface.send(.mouseDragged(CGPoint(x: 1900, y: 250)))
        harness.surface.send(.mouseUp(CGPoint(x: 1900, y: 250)))

        let editing = try #require(harness.surface.editings.first)
        #expect(editing.display.id == 2)
        #expect(editing.region.size == CGSize(width: 300, height: 150))
        #expect(editing.state.imageSize == CGSize(width: 1000, height: 700))
    }

    @Test("a plan that does not say what part of the display is usable has all of it usable")
    func wholeDisplayIsUsableWhenThePlanDoesNotSay() throws {
        let harness = harness(plan: plan(startsOn: 1))
        harness.start()
        let editing = try #require(harness.surface.editings.first)

        editing.setBarSize(CGSize(width: 480, height: 40))

        // The whole display is selected, so the bar is inside it, 8 above its foot: 956 − 8 − 40.
        let expected: CGFloat = 908
        #expect(editing.layout.bar?.minY == expected)
    }

    @Test("the editing starts with the tool that the editor remembers, which the plan carries")
    func editingHasTheMemoryOfThePlan() throws {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        memory.setLastTool(.spotlight)
        let harness = harness(
            plan: QuickEditPlan(memory: memory, visibleFrame: { _ in nil }, startsOn: 1))

        harness.start()

        let editing = try #require(harness.surface.editings.first)
        #expect(editing.state.tool == .spotlight)
    }

    @Test("a window session is not started on a display, whatever the plan names")
    func windowSessionIsNotStartedOnADisplay() {
        let window = WindowCandidate(
            windowID: 1, ownerPID: 500, appName: "Finder",
            frame: CGRect(x: 100, y: 100, width: 400, height: 300))
        let harness = Harness(
            mode: .window, candidates: [window], display: Harness.whole,
            quickEdit: plan(startsOn: 1))

        harness.start()

        #expect(harness.surface.editings.isEmpty)
        #expect(harness.outcomes.isEmpty)
    }

    @Test("a plan that names a display that is not there is a choosing like any other")
    func startsOnAMissingDisplay() {
        let harness = harness(plan: plan(startsOn: 99))

        harness.start()

        #expect(harness.surface.editings.isEmpty)
        #expect(harness.surface.updates.count == 1)
    }

    @Test("the whole display, confirmed with nothing drawn, is the region of the whole display")
    func wholeDisplayConfirmed() throws {
        let harness = harness(plan: plan(startsOn: 1))
        harness.start()
        let editing = try #require(harness.surface.editings.first)

        editing.confirm()

        #expect(
            harness.outcomes == [
                .region(display: Harness.whole.info, rect: Harness.whole.info.frame)
            ])
    }

    @Test("the usable part of the display comes from the plan: a Dock keeps the bar above it")
    func visibleFrameIsAsked() throws {
        var asked: [CGDirectDisplayID] = []
        // A menu bar of 33 points at the top and a Dock of 80 at the bottom, as the screen says it,
        // counted from the bottom.
        let plan = QuickEditPlan(
            memory: nil,
            visibleFrame: { id in
                asked.append(id)
                return CGRect(x: 0, y: 80, width: 1470, height: 843)
            }, startsOn: 1)
        let harness = harness(plan: plan)
        harness.start()
        let editing = try #require(harness.surface.editings.first)

        editing.setBarSize(CGSize(width: 480, height: 40))

        #expect(asked == [1])
        // The whole display is selected, so the bar is inside it, 8 above the Dock: the visible
        // part ends 876 down the display, which is 956 − 80.
        let expected: CGFloat = 876 - 8 - 40
        #expect(editing.layout.bar?.minY == expected)
    }
}
