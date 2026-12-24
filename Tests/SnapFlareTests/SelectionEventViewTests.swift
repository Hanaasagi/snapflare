import AppKit
import Testing

@testable import SnapFlare

/// The mouse handling of the overlay's event view, with synthesized events. No window is created:
/// a window would make the test process a foreground app. What these tests cannot reach, whether a
/// panel that is not activated is sent real mouse events, and the cursor, is for the L4 steps of
/// F-001 and F-002.
@MainActor
@Suite("SelectionEventView")
struct SelectionEventViewTests {
    private static let size = CGSize(width: 400, height: 300)

    private final class Reports {
        var inputs: [SelectionInput] = []
    }

    /// A view for a display whose bottom left corner is at `origin` in the global coordinates.
    private func makeView(origin: CGPoint = .zero, crosshair: Bool = true) -> (
        SelectionEventView, Reports
    ) {
        let reports = Reports()
        let view = SelectionEventView(
            size: Self.size, displayOrigin: origin, showsCrosshair: crosshair)
        view.onInput = { reports.inputs.append($0) }
        return (view, reports)
    }

    private func mouse(
        _ type: NSEvent.EventType, at point: NSPoint, modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func key(_ code: UInt16) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "x", charactersIgnoringModifiers: "x", isARepeat: false,
            keyCode: code)!
    }

    // MARK: Mouse

    @Test("a press, a drag and a release are reported in order, as global points")
    func dragSequence() {
        let (view, reports) = makeView()

        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 10, y: 20)))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 50, y: 60)))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 90, y: 100)))
        view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 90, y: 100)))

        #expect(
            reports.inputs == [
                .mouseDown(CGPoint(x: 10, y: 20)), .mouseDragged(CGPoint(x: 50, y: 60)),
                .mouseDragged(CGPoint(x: 90, y: 100)), .mouseUp(CGPoint(x: 90, y: 100)),
            ])
    }

    @Test("a move with no button down is reported")
    func moved() {
        let (view, reports) = makeView()

        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))

        #expect(reports.inputs == [.mouseMoved(CGPoint(x: 120, y: 80))])
    }

    @Test("points are global: the view adds where its display is, which may be negative")
    func globalPoints() {
        // A display to the left of and below the main one.
        let (view, reports) = makeView(origin: CGPoint(x: -1470, y: -200))

        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 100, y: 50)))
        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 0, y: 0)))

        #expect(
            reports.inputs == [
                .mouseMoved(CGPoint(x: -1370, y: -150)), .mouseDown(CGPoint(x: -1470, y: -200)),
            ])
    }

    @Test("a drag that goes past the edge of the display is still reported, for the model to clamp")
    func dragPastTheEdge() {
        let (view, reports) = makeView(origin: CGPoint(x: 100, y: 0))

        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: -30, y: 350)))

        #expect(reports.inputs == [.mouseDragged(CGPoint(x: 70, y: 350))])
    }

    @Test("the right button gives up")
    func rightButton() {
        let (view, reports) = makeView()

        view.rightMouseDown(with: mouse(.rightMouseDown, at: NSPoint(x: 10, y: 20)))

        #expect(reports.inputs == [.rightMouseDown])
    }

    @Test("a click with Control held is a right click and gives up, not a press")
    func controlClick() {
        let (view, reports) = makeView()

        view.mouseDown(
            with: mouse(.leftMouseDown, at: NSPoint(x: 10, y: 20), modifiers: [.control]))

        #expect(reports.inputs == [.rightMouseDown])
    }

    @Test("other buttons and what follows a right press are not reported")
    func otherButtons() {
        let (view, reports) = makeView()

        view.otherMouseDown(with: mouse(.otherMouseDown, at: NSPoint(x: 10, y: 20)))
        view.otherMouseUp(with: mouse(.otherMouseUp, at: NSPoint(x: 10, y: 20)))
        view.rightMouseDragged(with: mouse(.rightMouseDragged, at: NSPoint(x: 10, y: 20)))
        view.rightMouseUp(with: mouse(.rightMouseUp, at: NSPoint(x: 10, y: 20)))

        #expect(reports.inputs.isEmpty)
    }

    @Test("keys are swallowed: they are not reported and do not reach the beep of the responder")
    func keysAreSwallowed() {
        let (view, reports) = makeView()

        view.keyDown(with: key(0x00))
        view.keyDown(with: key(0x35))

        #expect(reports.inputs.isEmpty)
        #expect(view.acceptsFirstResponder)
    }

    // MARK: Cursor

    /// A view whose keeper writes the cursors it sets into a record, instead of setting them, and
    /// whose timer ticks when the test says so: a real cursor needs the screen.
    private func makeViewHoldingCursors(crosshair: Bool = true) -> (
        SelectionEventView, AppliedCursors, FakeRepeater
    ) {
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let view = SelectionEventView(
            size: Self.size, displayOrigin: .zero, showsCrosshair: crosshair,
            cursorKeeper: CursorKeeper(apply: applied.apply, repeater: timer.repeater))
        return (view, applied, timer)
    }

    // The system takes back a cursor that is set in the first moments of a region session, so the
    // cursor update, which is how it says that the cursor may have changed, starts a hold.
    @Test("the cursor update holds the crosshair: set at once, and set again for a while")
    func cursorUpdateHoldsTheCrosshair() {
        let (view, applied, timer) = makeViewHoldingCursors()

        view.cursorUpdate(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))

        #expect(applied.all.count == 1)
        #expect(timer.isRunning)

        timer.fire(CursorKeeper.repeats)

        #expect(applied.all.count == 1 + CursorKeeper.repeats)
        #expect(applied.all.allSatisfy { $0 === NSCursor.crosshair })
    }

    // A session started from the menu bar's menu gets no cursor update: the app is in front
    // already and the pointer is at rest. The crosshair has to go up with the overlay.
    @Test("the overlay holds the crosshair as it goes up, with no cursor update at all")
    func beginCursorHoldsTheCrosshair() {
        let (view, applied, timer) = makeViewHoldingCursors()

        view.beginCursor()

        #expect(applied.all.count == 1)
        #expect(applied.all.allSatisfy { $0 === NSCursor.crosshair })
        #expect(timer.isRunning)

        timer.fire(CursorKeeper.repeats)
        #expect(applied.all.count == 1 + CursorKeeper.repeats)
    }

    @Test("window mode holds nothing as it goes up: it never takes the front")
    func beginCursorInWindowMode() {
        let (view, applied, timer) = makeViewHoldingCursors(crosshair: false)

        view.beginCursor()

        #expect(applied.all.isEmpty)
        #expect(timer.isRunning == false)
    }

    @Test("each cursor update starts the hold over, on the same timer")
    func cursorUpdateAgain() {
        let (view, applied, timer) = makeViewHoldingCursors()
        let update = mouse(.mouseMoved, at: NSPoint(x: 120, y: 80))

        view.cursorUpdate(with: update)
        timer.fire(10)
        view.cursorUpdate(with: update)
        timer.fire(CursorKeeper.repeats)

        #expect(applied.all.count == 1 + 10 + 1 + CursorKeeper.repeats)
        #expect(timer.started == 1)
    }

    @Test("moves, presses and drags set no cursor: the hold is not tied to the mouse")
    func mouseEventsSetNoCursor() {
        let (view, applied, timer) = makeViewHoldingCursors()

        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 120, y: 80)))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 150, y: 90)))
        view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 150, y: 90)))

        #expect(applied.all.isEmpty)
        #expect(timer.started == 0)
    }

    @Test("a view for window mode holds no cursor, for only the app in front may set one")
    func noCursorInWindowMode() {
        let (view, applied, timer) = makeViewHoldingCursors(crosshair: false)

        view.cursorUpdate(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 120, y: 80)))

        #expect(applied.all.isEmpty)
        #expect(timer.started == 0)
    }

    @Test("releasing the cursor stops the hold, and a view that holds nothing stays quiet")
    func releasingTheCursor() {
        let (view, applied, timer) = makeViewHoldingCursors()
        view.releaseCursor()

        #expect(timer.stopped == 0)

        view.cursorUpdate(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        timer.fire(2)
        view.releaseCursor()
        timer.fire(2)

        #expect(timer.stopped == 1)
        #expect(applied.all.count == 1 + 2)
    }

    // MARK: View behavior

    @Test("the first press counts, so the click that starts a drag needs no focusing click")
    func firstMouse() {
        let (view, _) = makeView()

        #expect(view.acceptsFirstMouse(for: nil))
        #expect(!view.mouseDownCanMoveWindow)
    }

    @Test("every point of the display is this view's, and nothing outside it")
    func hitTesting() {
        let (view, _) = makeView()

        #expect(view.hitTest(CGPoint(x: 200, y: 150)) === view)
        #expect(view.hitTest(CGPoint(x: 0, y: 0)) === view)
        #expect(view.hitTest(CGPoint(x: 500, y: 150)) == nil)
    }

    @Test("it fills its display, in the geometry of a view with the origin at the bottom left")
    func geometry() {
        let (view, _) = makeView()

        #expect(view.frame == CGRect(origin: .zero, size: Self.size))
        #expect(!view.isFlipped)
    }

    @Test("the tracking areas send moves in any state of the app, and keep themselves current")
    func trackingAreas() {
        let (view, _) = makeView()

        view.updateTrackingAreas()
        view.updateTrackingAreas()

        #expect(view.trackingAreas.count == 2)
        let moves = view.trackingAreas.filter { $0.options.contains(.mouseMoved) }
        #expect(moves.count == 1)
        #expect(moves.first?.options.contains(.activeAlways) == true)
        #expect(moves.first?.options.contains(.inVisibleRect) == true)
        #expect(moves.first?.owner === view)
    }

    // NSTrackingArea.h: "NSTrackingActiveAlways ... Not supported for NSTrackingCursorUpdate". The
    // cursor update has an area of its own, for the app being the active one, which a region
    // session makes it.
    @Test("the cursor update has an area with an option the system supports for it")
    func cursorUpdateArea() {
        let (view, _) = makeView()

        view.updateTrackingAreas()

        let updates = view.trackingAreas.filter { $0.options.contains(.cursorUpdate) }
        #expect(updates.count == 1)
        #expect(updates.first?.options.contains(.activeAlways) == false)
        #expect(updates.first?.options.contains(.activeInActiveApp) == true)
        #expect(updates.first?.options.contains(.inVisibleRect) == true)
        #expect(updates.first?.owner === view)
    }
}
