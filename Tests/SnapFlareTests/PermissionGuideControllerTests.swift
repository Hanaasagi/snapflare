import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// The window of the card, as the controller sees it: it writes down what it was asked.
@MainActor
final class FakeGuidePanel: PermissionGuidePanelDriving {
    enum Event: Equatable {
        case present(CGRect, above: Int)
        case move(CGRect)
        case orderAbove(Int)
        case hide
        case mouseThrough(Bool)
    }

    private(set) var events: [Event] = []
    let state: PermissionGuideCardState
    let actions: PermissionGuideActions
    /// What `isAbove` answers.
    var isInFront = true

    init(state: PermissionGuideCardState, actions: PermissionGuideActions) {
        self.state = state
        self.actions = actions
    }

    func present(at frame: CGRect, above windowNumber: Int) {
        events.append(.present(frame, above: windowNumber))
    }
    func move(to frame: CGRect) { events.append(.move(frame)) }
    func orderAbove(windowNumber: Int) { events.append(.orderAbove(windowNumber)) }
    func isAbove(windowNumber: Int) -> Bool { isInFront }
    func hide() { events.append(.hide) }
    func setMouseThrough(_ on: Bool) { events.append(.mouseThrough(on)) }
}

@MainActor
final class FakeFrameTicker: FrameTicker {
    private var handler: (@MainActor () -> Void)?
    private(set) var starts = 0
    private(set) var stops = 0

    var isRunning: Bool { handler != nil }

    func start(_ handler: @escaping @MainActor () -> Void) {
        starts += 1
        self.handler = handler
    }

    func stop() {
        stops += 1
        handler = nil
    }

    /// One frame of the display.
    func fire() { handler?() }
}

/// What the controller is run on: a window source, a clock, a ticker and a panel that a test
/// moves by hand.
@MainActor
final class GuideHarness {
    let windows = FakeSettingsWindows()
    let ticker = FakeFrameTicker()
    let scheduler = ManualScheduler()
    let asker = ScriptedAsker()
    private(set) var panels: [FakeGuidePanel] = []
    private(set) var announcements: [String] = []
    private(set) var appeared = 0
    var now: TimeInterval = 1_000
    let controller: PermissionGuideController

    /// The one display of the probes, 1470 × 956 points with the menu bar over the top.
    static let display = PermissionGuideGeometry.Display(
        frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
        visibleFrame: CGRect(x: 0, y: 0, width: 1470, height: 923))

    /// How high the card is in each state, in the tests: A is the high one.
    static func height(of step: PermissionGuideModel.Step) -> CGFloat {
        step == .turnOn ? 128 : 96
    }

    init(version: PermissionGuideVersion = .init(majorVersion: 26, minorVersion: 6)) {
        var harness: GuideHarness?
        let environment = PermissionGuideController.Environment(
            version: version, source: windows, ticker: ticker, scheduler: scheduler,
            clock: { harness?.now ?? 0 }, displays: { [Self.display] }, primaryHeight: { 956 },
            locale: { Locale(identifier: "en") },
            measure: { step, _ in
                CGSize(width: PermissionGuideGeometry.cardWidth, height: Self.height(of: step))
            },
            makePanel: { state, actions in
                let panel = FakeGuidePanel(state: state, actions: actions)
                harness?.panels.append(panel)
                return panel
            },
            ask: { [asker] in await asker.ask() },
            announce: { harness?.announcements.append($0) },
            appURL: URL(fileURLWithPath: "/Applications/SnapFlare.app"), icon: NSImage())
        controller = PermissionGuideController(environment: environment)
        harness = self
        controller.onAppeared = { [unowned self] in appeared += 1 }
    }

    /// One frame of the display, `seconds` after the last.
    func frame(after seconds: TimeInterval = 1.0 / 60) {
        now += seconds
        ticker.fire()
    }

    var panel: FakeGuidePanel? { panels.last }
}

extension SettingsWindow {
    /// What the window server reports for the default window, and the frame of its card in the
    /// coordinates of the screen: the window is at (196, 79) and 723 × 575, which leaves no room
    /// below it, so the card is to its right.
    static let sampleScreenFrame = CGRect(x: 196, y: 79, width: 723, height: 575)
}

@Suite("PermissionGuideController")
@MainActor
struct PermissionGuideControllerTests {
    /// The frame that the window of the card has beside the sample window, for the card in `step`.
    private func expectedFrame(
        step: PermissionGuideModel.Step = .turnOn, window: CGRect = SettingsWindow.sampleScreenFrame
    ) -> CGRect {
        let size = CGSize(
            width: PermissionGuideGeometry.cardWidth, height: GuideHarness.height(of: step))
        let result = PermissionGuideGeometry.place(
            size: size, window: window, visible: GuideHarness.display.visibleFrame)
        return PermissionGuideGeometry.panelFrame(
            forCard: result.frame, placement: result.placement)
    }

    // MARK: Beginning

    @Test("beginning the guide starts the work, and shows nothing yet")
    func begin() {
        let harness = GuideHarness()
        #expect(!harness.controller.isActive)
        harness.controller.begin()
        #expect(harness.controller.isActive)
        #expect(harness.ticker.starts == 1)
        #expect(harness.ticker.isRunning)
        // The polling, and the check of the order.
        #expect(harness.scheduler.pending == 2)
        #expect(harness.panels.isEmpty)
        #expect(!harness.controller.isCardVisible)
        #expect(harness.controller.step == .turnOn)
    }

    @Test("the card comes up beside the window when it is found, and is announced once")
    func cardAppears() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        #expect(panel.events == [.present(expectedFrame(), above: 7)])
        #expect(harness.controller.isCardVisible)
        #expect(harness.announcements == ["Turn on the switch for SnapFlare"])
        #expect(harness.appeared == 1)
        #expect(panel.state.step == .turnOn)
        #expect(panel.state.placement == .right)
    }

    @Test("a window that does not move leaves the card alone, and one that moves takes it along")
    func following() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.frame()
        harness.frame()
        let panel = try #require(harness.panel)
        #expect(panel.events.count == 1)
        // The window goes 100 points to the right and 60 down (the window server counts from the top).
        harness.windows.show(.sample(x: 296, y: 362))
        harness.frame()
        let moved = SettingsWindow.sampleScreenFrame.offsetBy(dx: 100, dy: -60)
        #expect(panel.events.last == .move(expectedFrame(window: moved)))
        #expect(panel.events.count == 2)
        // Announced, and called back, once.
        #expect(harness.announcements.count == 1)
        #expect(harness.appeared == 1)
    }

    @Test("the card is where there is room: below the window when it has the room")
    func below() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        // 723 × 575 at the top left: 33 points of the menu bar above, 348 below.
        harness.windows.show(.sample(x: 100, y: 40))
        harness.frame()
        let panel = try #require(harness.panel)
        #expect(panel.state.placement == .below)
    }

    // MARK: Not finding a window

    @Test("with no window of System Settings in five seconds, the guide gives up and shows nothing")
    func noWindow() {
        let harness = GuideHarness()
        harness.controller.begin()
        for _ in 0..<4 { harness.frame(after: 1) }
        #expect(harness.controller.isActive)
        harness.frame(after: 1.1)
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .tracker(.noWindowFound))
        #expect(harness.panels.isEmpty)
        #expect(harness.appeared == 0)
        #expect(harness.announcements.isEmpty)
        #expect(harness.ticker.stops == 1)
        #expect(!harness.ticker.isRunning)
        #expect(harness.scheduler.pending == 0)
    }

    // MARK: A window that goes and comes

    @Test(
        "a window that is gone for half a second hides the card, and it is back when the window is")
    func hidesAndReturns() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        harness.windows.hideEverything()
        // The half second counts from the first frame that does not find the window.
        harness.frame(after: 0.3)
        harness.frame(after: 0.3)
        #expect(harness.controller.isCardVisible)
        harness.frame(after: 0.3)
        #expect(!harness.controller.isCardVisible)
        #expect(panel.events.last == .hide)
        harness.windows.show(.sample())
        harness.frame(after: 0.1)
        #expect(harness.controller.isCardVisible)
        #expect(panel.events.last == .present(expectedFrame(), above: 7))
        // The same card: it is announced once, and was not made again.
        #expect(harness.panels.count == 1)
        #expect(harness.announcements.count == 1)
        #expect(harness.appeared == 1)
    }

    @Test("when System Settings quits, the guide ends and the card goes")
    func settingsQuits() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        harness.windows.hideEverything()
        harness.windows.running = false
        harness.frame(after: 0.2)
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .tracker(.systemSettingsQuit))
        #expect(panel.events.last == .hide)
        #expect(!harness.ticker.isRunning)
        #expect(harness.scheduler.pending == 0)
    }

    @Test("after fifteen minutes the guide ends")
    func timeUp() {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.frame(after: 899)
        #expect(harness.controller.isActive)
        harness.frame(after: 1.5)
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .tracker(.timedOut))
        #expect(harness.panel?.events.last == .hide)
    }

    // MARK: Closing

    @Test("the user closes the card, and it does not come back by itself")
    func closing() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.close()
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .closed)
        #expect(panel.events.last == .hide)
        let events = panel.events
        harness.frame()
        harness.frame(after: 3)
        #expect(panel.events == events)
        #expect(harness.panels.count == 1)
        #expect(harness.scheduler.pending == 0)
    }

    @Test("beginning again after a close shows the card again, as a new guide")
    func beginAfterClose() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        try #require(harness.panel).actions.close()
        harness.controller.begin()
        #expect(harness.controller.isActive)
        harness.frame()
        #expect(harness.panels.count == 2)
        #expect(harness.controller.isCardVisible)
        #expect(harness.appeared == 2)
        #expect(harness.announcements.count == 2)
        #expect(harness.controller.step == .turnOn)
    }

    @Test("ending the guide takes the card away and stops everything")
    func ending() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.controller.end()
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .stopped)
        #expect(try #require(harness.panel).events.last == .hide)
        #expect(!harness.ticker.isRunning)
        #expect(harness.scheduler.pending == 0)
        // And ending it again changes nothing.
        harness.controller.end()
        #expect(harness.ticker.stops == 1)
    }

    @Test("ending the guide in the middle of a drag gives the pointer back to the card")
    func endingDuringDrag() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.dragBegan()
        harness.controller.end()
        #expect(panel.events.suffix(2) == [.mouseThrough(false), .hide])
    }

    // MARK: Beginning while a guide is up

    @Test("beginning again while the guide is up takes the card back to A, and lines it up again")
    func beginWhileUp() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.notListed()
        harness.frame()
        #expect(harness.controller.step == .drag)
        #expect(panel.events.last == .move(expectedFrame(step: .drag)))
        harness.controller.begin()
        #expect(harness.controller.step == .turnOn)
        #expect(panel.state.step == .turnOn)
        // One guide: not another ticker, polling or card.
        #expect(harness.ticker.starts == 1)
        #expect(harness.scheduler.pending == 2)
        harness.frame()
        #expect(harness.panels.count == 1)
        // The card is the height of A again.
        #expect(panel.events.last == .move(expectedFrame(step: .turnOn)))
    }

    // MARK: The states of the card

    @Test("the user says the app is not in the list: B before macOS 27.3, and C from it")
    func notListed() throws {
        let before = GuideHarness(version: .init(majorVersion: 26, minorVersion: 6))
        before.controller.begin()
        before.windows.show(.sample())
        before.frame()
        try #require(before.panel).actions.notListed()
        #expect(before.controller.step == .drag)
        #expect(try #require(before.panel).state.card.title == "Drag SnapFlare into the list above")

        let after = GuideHarness(version: .init(majorVersion: 27, minorVersion: 3))
        after.controller.begin()
        after.windows.show(.sample())
        after.frame()
        try #require(after.panel).actions.notListed()
        #expect(after.controller.step == .clickPlus)
        #expect(try #require(after.panel).state.card.title == "Click + below the list")
    }

    @Test("a card that changes its text changes its size, and the window of the card follows")
    func newStateNewSize() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.notListed()
        harness.frame()
        #expect(panel.events.last == .move(expectedFrame(step: .drag)))
        #expect(expectedFrame(step: .drag) != expectedFrame(step: .turnOn))
    }

    @Test("a drop of the icon that does not turn the switch on does not end the guide")
    func dropIsNotAllowance() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.notListed()
        panel.actions.dragBegan()
        panel.actions.dragEnded()
        #expect(harness.controller.step == .drag)
        // The permission is asked for, and the answer is no: the card stays at B.
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        harness.asker.answer(false)
        await settle()
        #expect(harness.controller.step == .drag)
        #expect(panel.state.step == .drag)
        #expect(harness.controller.isActive)
        #expect(harness.controller.lastEnding == nil)
    }

    @Test("the pointer goes through the card while the icon is dragged, and comes back after")
    func dragMouseThrough() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.notListed()
        panel.actions.dragBegan()
        #expect(panel.events.last == .mouseThrough(true))
        panel.actions.dragEnded()
        #expect(panel.events.last == .mouseThrough(false))
        #expect(harness.controller.step == .drag)
    }

    // MARK: The permission

    @Test("the permission is asked for every 1.5 seconds, and a yes ends the guide")
    func polling() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        #expect(harness.asker.asked == 1)
        harness.asker.answer(false)
        await settle()
        #expect(harness.controller.isActive)
        #expect(harness.controller.step == .turnOn)
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 2 })
        harness.asker.answer(true)
        await settle(until: { !harness.controller.isActive })
        #expect(!harness.controller.isActive)
        #expect(harness.controller.lastEnding == .allowed)
    }

    @Test("when the permission is there the card goes, and nothing is followed or asked any more")
    func allowedTakesTheCardAway() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        harness.asker.answer(true)
        await settle(until: { !harness.controller.isActive })
        // The card says nothing of its own: macOS asks the user to quit and reopen the app, and
        // a second card beside its alert would be a second question.
        #expect(panel.events.last == .hide)
        #expect(!harness.controller.isCardVisible)
        #expect(!harness.ticker.isRunning)
        #expect(harness.scheduler.pending == 0)
        #expect(harness.panels.count == 1)
        harness.scheduler.advance(by: 10)
        await settle()
        #expect(harness.asker.asked == 1)
    }

    @Test("a drop that is followed by a yes ends the guide")
    func dropThenYes() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.actions.notListed()
        panel.actions.dragBegan()
        panel.actions.dragEnded()
        #expect(harness.controller.step == .drag)
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        harness.asker.answer(true)
        await settle(until: { !harness.controller.isActive })
        #expect(harness.controller.lastEnding == .allowed)
        #expect(panel.events.last == .hide)
    }

    @Test("a yes that comes before the card was on screen ends the guide, and the card never comes")
    func allowedBeforeTheCard() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        harness.asker.answer(true)
        await settle(until: { !harness.controller.isActive })
        #expect(harness.controller.lastEnding == .allowed)
        harness.windows.show(.sample())
        harness.frame()
        #expect(harness.panels.isEmpty)
        #expect(harness.appeared == 0)
    }

    @Test("beginning again after the permission was there starts a new guide")
    func beginAfterAllowed() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        harness.asker.answer(true)
        await settle(until: { !harness.controller.isActive })
        harness.controller.begin()
        #expect(harness.controller.isActive)
        #expect(harness.controller.lastEnding == nil)
        #expect(harness.controller.step == .turnOn)
        harness.frame()
        #expect(harness.panels.count == 2)
        #expect(harness.controller.isCardVisible)
    }

    @Test("an answer that comes after the guide ended changes nothing")
    func lateYes() async throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        harness.scheduler.advance(by: 1.5)
        await settle(until: { harness.asker.asked == 1 })
        let panel = try #require(harness.panel)
        panel.actions.close()
        let events = panel.events.count
        harness.asker.answer(true)
        await settle()
        #expect(harness.controller.lastEnding == .closed)
        #expect(panel.events.count == events)
        #expect(!harness.controller.isActive)
    }

    // MARK: The order of the windows

    @Test("a card that something was raised over is put back in front of System Settings")
    func puttingBack() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        harness.scheduler.advance(by: 1)
        // In front: nothing to do.
        #expect(!panel.events.contains(.orderAbove(7)))
        panel.isInFront = false
        // The order is looked at every quarter of a second, not sooner.
        harness.scheduler.advance(by: 0.125)
        #expect(panel.events.last != .orderAbove(7))
        harness.scheduler.advance(by: 0.125)
        #expect(panel.events.last == .orderAbove(7))
    }

    @Test("when System Settings is activated the card is put back at once")
    func activation() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        panel.isInFront = false
        harness.controller.settingsWasActivated()
        #expect(panel.events.last == .orderAbove(7))
        panel.isInFront = true
        let count = panel.events.count
        harness.controller.settingsWasActivated()
        #expect(panel.events.count == count)
    }

    @Test("a card that is hidden is not put back, and neither is one of a guide that is over")
    func noOrderingWhenNotShown() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        harness.windows.hideEverything()
        harness.frame(after: 0.1)
        harness.frame(after: 0.6)
        #expect(!harness.controller.isCardVisible)
        panel.isInFront = false
        harness.controller.settingsWasActivated()
        #expect(!panel.events.contains(.orderAbove(7)))
        harness.controller.end()
        harness.controller.settingsWasActivated()
        #expect(!panel.events.contains(.orderAbove(7)))
    }

    // MARK: Where the card goes

    @Test("the frames of the window server are turned into those of the screen for the card")
    func coordinates() throws {
        let harness = GuideHarness()
        harness.controller.begin()
        // The window server counts from the top: (196, 302) and 575 high is at y = 956 - 877 = 79.
        harness.windows.show(.sample())
        harness.frame()
        let panel = try #require(harness.panel)
        // On the right of the window (it has no room below), with the tip band on the left.
        guard case .present(let frame, _) = panel.events[0] else {
            Issue.record("the card was not shown")
            return
        }
        #expect(
            frame.minX == SettingsWindow.sampleScreenFrame.maxX + PermissionGuideGeometry.gap
                - PermissionGuideGeometry.tipHeight)
        #expect(
            frame.width == PermissionGuideGeometry.cardWidth + PermissionGuideGeometry.tipHeight)
        #expect(frame.height == GuideHarness.height(of: .turnOn))
    }
}
