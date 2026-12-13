import AppKit
import Combine
import Testing

@testable import SnapFlare

/// Where the buttons of the tools are, said by hand.
@MainActor
private final class FakeAnchors: AttributeLayerAnchoring {
    var frames: [EditorTool: CGRect] = [:]
    let moved = PassthroughSubject<Void, Never>()

    func frameOnScreen(of tool: EditorTool) -> CGRect? { frames[tool] }
    var toolFramesChanged: AnyPublisher<Void, Never> { moved.eraseToAnyPublisher() }
}

/// A layer that only writes down what it is told.
@MainActor
private final class FakeLayer: AttributeLayerPresenting {
    var size = CGSize(width: 451, height: 47)
    private(set) var shown: [AttributeLayerGeometry.Placement] = []
    private(set) var hidden = 0
    private(set) var isOn = false

    func fittingSize() -> CGSize { size }

    func show(_ placement: AttributeLayerGeometry.Placement) {
        shown.append(placement)
        isOn = true
    }

    func hide() {
        hidden += 1
        isOn = false
    }
}

/// What the window is like, said by hand: on a display of 1470 × 923 points whose menu bar takes
/// the top 33, with the window in the middle of it and the arrow button in its bar.
@MainActor
private final class FakeWindowWorld {
    var isOnScreen = true
    var hasSheet = false
    var frame = CGRect(x: 100, y: 100, width: 900, height: 700)
    var visible = CGRect(x: 0, y: 0, width: 1470, height: 923)

    var facts: AttributeLayerWindowFacts {
        AttributeLayerWindowFacts(
            isOnScreen: { self.isOnScreen }, hasSheet: { self.hasSheet }, frame: { self.frame },
            visibleFrame: { self.visible })
    }

    /// The button of a tool in the bar of the window: 28 × 24, 26 points under the top of it
    /// (the middle of a bar of 52), `x` from the left edge.
    func button(at x: CGFloat) -> CGRect {
        CGRect(x: frame.minX + x, y: frame.maxY - 26 - 12, width: 28, height: 24)
    }
}

@MainActor
@Suite("AttributeLayerController")
struct AttributeLayerControllerTests {
    /// Everything a controller is made of, with the buttons of the tools laid out in a row.
    @MainActor
    private struct Harness {
        let state: EditorState
        let anchors = FakeAnchors()
        let layer = FakeLayer()
        let scheduler = ManualScheduler()
        let world = FakeWindowWorld()
        let window: NSWindow
        let controller: AttributeLayerController

        /// Where the button of the `index`-th tool is, from the left edge of the window.
        static func buttonX(_ index: Int) -> CGFloat { 200 + 32 * CGFloat(index) }

        init(tool: EditorTool = .arrow) {
            _ = NSApplication.shared
            state = EditorState(
                imageSize: CGSize(width: 400, height: 300),
                viewport: CGSize(width: 800, height: 600))
            state.selectTool(tool)
            window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
                backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            controller = AttributeLayerController(
                window: window, state: state, anchors: anchors, presenter: layer,
                scheduler: scheduler, facts: world.facts)
            layOutTheBar()
        }

        /// The bar is laid out: every tool has its button.
        func layOutTheBar() {
            for (index, tool) in EditorTool.allCases.enumerated() {
                anchors.frames[tool] = world.button(at: Self.buttonX(index))
            }
        }

        func post(_ name: Notification.Name) {
            NotificationCenter.default.post(name: name, object: window)
        }

        /// The turn of the main loop that comes after a change.
        func turn() { scheduler.advance(by: 0) }
    }

    // MARK: Where it goes

    @Test("the layer is above the button of the tool, the caret on the button")
    func above() throws {
        let h = Harness()
        h.controller.refresh()

        let placement = try #require(h.layer.shown.last)
        let anchor = try #require(h.anchors.frames[.arrow])
        #expect(placement.edge == .above)
        #expect(placement.frame.minY == anchor.maxY + AttributeLayerGeometry.tipGap)
        #expect(placement.frame.size == h.layer.size)
        #expect(placement.frame.minX + placement.caretX == anchor.midX)
        #expect(h.controller.placement == placement)
    }

    @Test("it goes by the button of the tool that is on: another tool, another place")
    func followsTheTool() throws {
        let h = Harness()
        h.controller.refresh()
        let first = try #require(h.layer.shown.last)

        h.state.selectTool(.pen)
        h.turn()
        let second = try #require(h.layer.shown.last)
        let pen = try #require(h.anchors.frames[.pen])
        #expect(second != first)
        #expect(second.frame.minX + second.caretX == pen.midX)
        #expect(h.layer.shown.count == 2)
    }

    @Test("a window at the top of the screen has the layer under the button, the caret on top")
    func belowAtTheTopOfTheScreen() throws {
        let h = Harness()
        // The top of the window is the top of the visible area: nothing above it.
        h.world.frame = CGRect(x: 100, y: 223, width: 900, height: 700)
        h.layOutTheBar()
        h.controller.refresh()

        let placement = try #require(h.layer.shown.last)
        let anchor = try #require(h.anchors.frames[.arrow])
        #expect(placement.edge == .below)
        #expect(placement.frame.maxY == anchor.minY - AttributeLayerGeometry.tipGap)
    }

    @Test("a window that is moved to the top of the screen turns the layer over, at once")
    func movedToTheTop() throws {
        let h = Harness()
        h.controller.refresh()
        #expect(h.layer.shown.last?.edge == .above)

        h.world.frame = CGRect(x: 100, y: 223, width: 900, height: 700)
        h.layOutTheBar()
        h.post(NSWindow.didMoveNotification)

        // No turn of the main loop is waited for: the layer is not a step behind its window.
        #expect(h.scheduler.pending == 0)
        #expect(h.layer.shown.last?.edge == .below)
        #expect(h.layer.shown.count == 2)
    }

    @Test("a window that is resized has the layer put again, at once")
    func resized() throws {
        let h = Harness()
        h.controller.refresh()
        let before = try #require(h.layer.shown.last)
        #expect(before.frame.minX > h.world.frame.minX + AttributeLayerGeometry.windowMargin)

        // The window is narrower than the layer is wide, and the layer is at its left edge, 8
        // points in; the buttons are where they were.
        h.world.frame = CGRect(x: 100, y: 100, width: 400, height: 700)
        h.layOutTheBar()
        h.post(NSWindow.didResizeNotification)

        #expect(h.scheduler.pending == 0)
        let after = try #require(h.layer.shown.last)
        #expect(after != before)
        #expect(after.frame.minX == h.world.frame.minX + AttributeLayerGeometry.windowMargin)
    }

    @Test("a window on another display has the layer put for that display")
    func otherScreen() throws {
        let h = Harness()
        h.controller.refresh()
        #expect(h.layer.shown.last?.edge == .above)

        // A shorter display: the window is at its top now.
        h.world.visible = CGRect(x: 1470, y: 0, width: 1280, height: 800)
        h.world.frame = CGRect(x: 1600, y: 100, width: 900, height: 700)
        h.layOutTheBar()
        h.post(NSWindow.didChangeScreenNotification)
        h.turn()

        #expect(h.layer.shown.last?.edge == .below)
    }

    @Test("a change of the displays is answered in a turn of the main loop")
    func screenParameters() {
        let h = Harness()
        h.controller.refresh()
        h.world.visible = CGRect(x: 0, y: 0, width: 1470, height: 700)
        h.world.frame = CGRect(x: 100, y: 0, width: 900, height: 700)
        h.layOutTheBar()
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        h.turn()
        #expect(h.layer.shown.last?.edge == .below)
    }

    // MARK: Whether it is there

    @Test("the select tool with nothing selected has no layer, and nothing is told to the layer")
    func nothingToShow() {
        let h = Harness(tool: .select)
        h.controller.refresh()
        #expect(h.layer.shown.isEmpty)
        #expect(h.layer.hidden == 0)
        #expect(h.controller.placement == nil)
    }

    @Test("the layer goes when the tool has nothing to set, and comes back with the next tool")
    func comesAndGoesWithTheTool() {
        let h = Harness()
        h.controller.refresh()
        #expect(h.layer.isOn)

        h.state.selectTool(.select)
        h.turn()
        #expect(!h.layer.isOn)
        #expect(h.layer.hidden == 1)
        #expect(h.controller.placement == nil)

        h.state.selectTool(.rectangle)
        h.turn()
        #expect(h.layer.isOn)
    }

    @Test("a click on the tool that is on puts the layer away, and the next one brings it back")
    func fold() {
        let h = Harness()
        h.controller.refresh()
        #expect(h.layer.isOn)

        h.state.pressTool(.arrow)
        h.turn()
        #expect(!h.layer.isOn)

        h.state.pressTool(.arrow)
        h.turn()
        #expect(h.layer.isOn)
        #expect(h.layer.shown.count == 2)
    }

    @Test("a button that has not been laid out has no layer, and the layer comes when it is")
    func waitsForTheBar() {
        let h = Harness()
        h.anchors.frames = [:]
        h.controller.refresh()
        #expect(h.layer.shown.isEmpty)

        h.layOutTheBar()
        h.anchors.moved.send()
        #expect(h.scheduler.pending == 1)
        h.turn()
        #expect(h.layer.isOn)
    }

    @Test("a layer with no size is not shown")
    func noSize() {
        let h = Harness()
        h.layer.size = .zero
        h.controller.refresh()
        #expect(h.layer.shown.isEmpty)

        h.layer.size = CGSize(width: 451, height: 47)
        h.controller.refresh()
        #expect(h.layer.isOn)
    }

    @Test("a window that is not on the screen has no layer")
    func windowNotOnTheScreen() {
        let h = Harness()
        h.world.isOnScreen = false
        h.controller.refresh()
        #expect(h.layer.shown.isEmpty)

        h.world.isOnScreen = true
        h.controller.refresh()
        #expect(h.layer.isOn)
    }

    @Test("a window that is minimized takes the layer with it, and brings it back")
    func miniaturized() {
        let h = Harness()
        h.controller.refresh()

        h.world.isOnScreen = false
        h.post(NSWindow.didMiniaturizeNotification)
        h.turn()
        #expect(!h.layer.isOn)

        h.world.isOnScreen = true
        h.post(NSWindow.didDeminiaturizeNotification)
        h.turn()
        #expect(h.layer.isOn)
    }

    @Test("a sheet takes the layer away: it would be a control that the sheet cannot reach")
    func sheet() {
        let h = Harness()
        h.controller.refresh()

        h.world.hasSheet = true
        h.post(NSWindow.willBeginSheetNotification)
        h.turn()
        #expect(!h.layer.isOn)

        h.world.hasSheet = false
        h.post(NSWindow.didEndSheetNotification)
        h.turn()
        #expect(h.layer.isOn)
    }

    // MARK: Full screen

    @Test("going full screen takes the layer away at once, and it stays away through the move")
    func fullScreenTransition() {
        let h = Harness()
        h.controller.refresh()

        h.post(NSWindow.willEnterFullScreenNotification)
        #expect(!h.layer.isOn)

        // The window moves and grows many times on the way; none of it brings the layer back.
        h.world.frame = CGRect(x: 0, y: 0, width: 1470, height: 923)
        h.post(NSWindow.didMoveNotification)
        h.post(NSWindow.didResizeNotification)
        h.turn()
        #expect(!h.layer.isOn)

        h.post(NSWindow.didEnterFullScreenNotification)
        h.turn()
        #expect(h.layer.isOn)
    }

    @Test("a transition that is never ended does not take the layer away for good")
    func fullScreenThatFails() {
        let h = Harness()
        h.controller.refresh()

        // A full screen that fails to start says that it started, and never that it is over.
        h.post(NSWindow.willEnterFullScreenNotification)
        h.scheduler.advance(by: AttributeLayerController.fullScreenTimeout - 0.5)
        #expect(!h.layer.isOn)

        h.scheduler.advance(by: 0.5)
        #expect(h.layer.isOn)
    }

    @Test("a transition that ends, or a window that closes, leaves nothing waiting")
    func nothingWaitsAfterTheTransition() {
        let ended = Harness()
        ended.controller.refresh()
        ended.post(NSWindow.willEnterFullScreenNotification)
        #expect(ended.scheduler.pending == 1)
        ended.post(NSWindow.didEnterFullScreenNotification)
        ended.turn()
        #expect(ended.layer.isOn)
        #expect(ended.scheduler.pending == 0)

        let closed = Harness()
        closed.controller.refresh()
        closed.post(NSWindow.willExitFullScreenNotification)
        #expect(closed.scheduler.pending == 1)
        closed.controller.close()
        #expect(closed.scheduler.pending == 0)
    }

    @Test("full screen is a window at the top of the screen: the layer is under the button")
    func inFullScreen() throws {
        let h = Harness()
        h.controller.refresh()
        h.post(NSWindow.willEnterFullScreenNotification)
        h.world.frame = h.world.visible
        h.layOutTheBar()
        h.post(NSWindow.didEnterFullScreenNotification)
        h.turn()

        #expect(try #require(h.layer.shown.last).edge == .below)
    }

    @Test("coming back from full screen has the layer put where the window is then")
    func leavingFullScreen() throws {
        let h = Harness()
        h.world.frame = h.world.visible
        h.layOutTheBar()
        h.controller.refresh()
        #expect(h.layer.shown.last?.edge == .below)

        h.post(NSWindow.willExitFullScreenNotification)
        #expect(!h.layer.isOn)
        h.world.frame = CGRect(x: 100, y: 100, width: 900, height: 700)
        h.layOutTheBar()
        h.post(NSWindow.didExitFullScreenNotification)
        h.turn()

        #expect(try #require(h.layer.shown.last).edge == .above)
    }

    // MARK: Telling the layer

    @Test("the layer is told only when what it is told is not what it was")
    func toldOnlyOnChange() {
        let h = Harness()
        h.controller.refresh()
        h.controller.refresh()
        h.post(NSWindow.didMoveNotification)
        h.post(NSWindow.didResizeNotification)
        #expect(h.layer.shown.count == 1)

        // Nothing to show, twice: told once.
        h.state.selectTool(.select)
        h.controller.refresh()
        h.controller.refresh()
        #expect(h.layer.hidden == 1)
    }

    @Test("a change of the state is answered in a turn of the main loop of its own, once for all")
    func oneTurnForManyChanges() throws {
        let h = Harness()
        h.controller.refresh()
        let told = h.layer.shown.count

        h.state.selectTool(.rectangle)
        h.state.setFilled(true)
        h.state.setColor(.blue)
        h.state.selectTool(.ellipse)
        // Nothing has happened yet, and one turn is waiting.
        #expect(h.layer.shown.count == told)
        #expect(h.scheduler.pending == 1)

        h.turn()
        #expect(h.scheduler.pending == 0)
        #expect(h.layer.shown.count == told + 1)
        // And it is for the tool that is on at the end of them.
        let placement = try #require(h.layer.shown.last)
        let ellipse = try #require(h.anchors.frames[.ellipse])
        #expect(placement.frame.minX + placement.caretX == ellipse.midX)
    }

    @Test("a card that wants another size is put again for it")
    func cardSizeChanges() throws {
        let h = Harness()
        h.controller.refresh()
        #expect(try #require(h.layer.shown.last).frame.width == 451)

        h.layer.size = CGSize(width: 512, height: 47)
        h.controller.refreshSoon()
        h.controller.refreshSoon()
        #expect(h.scheduler.pending == 1)
        h.turn()

        #expect(try #require(h.layer.shown.last).frame.width == 512)
        #expect(h.layer.shown.count == 2)
    }

    // MARK: When the window closes

    @Test("closing takes the layer away, and nothing that comes after brings it back")
    func close() {
        let h = Harness()
        h.controller.refresh()
        #expect(h.layer.isOn)

        h.controller.close()
        #expect(!h.layer.isOn)
        #expect(h.controller.placement == nil)

        h.state.selectTool(.pen)
        h.post(NSWindow.didMoveNotification)
        h.anchors.moved.send()
        h.controller.refresh()
        h.controller.refreshSoon()
        h.turn()
        #expect(!h.layer.isOn)
        #expect(h.layer.shown.count == 1)
        #expect(h.scheduler.pending == 0)
    }

    @Test("closing with work waiting cancels it")
    func closeCancelsTheTurn() {
        let h = Harness()
        h.controller.refresh()
        h.state.selectTool(.pen)
        #expect(h.scheduler.pending == 1)

        h.controller.close()
        #expect(h.scheduler.pending == 0)
    }

    @Test("closing twice is closing")
    func closeTwice() {
        let h = Harness()
        h.controller.refresh()
        h.controller.close()
        h.controller.close()
        #expect(h.layer.hidden == 1)
    }

    @Test("the notifications of another window are not about this one")
    func otherWindows() {
        let h = Harness()
        h.controller.refresh()
        let other = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
            backing: .buffered, defer: true)
        other.isReleasedWhenClosed = false

        h.world.frame = CGRect(x: 100, y: 223, width: 900, height: 700)
        h.layOutTheBar()
        NotificationCenter.default.post(name: NSWindow.didMoveNotification, object: other)
        #expect(h.layer.shown.count == 1)
        #expect(h.layer.shown.last?.edge == .above)
    }
}
