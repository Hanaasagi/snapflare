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

    private final class Cursors {
        var set: [NSCursor] = []
    }

    /// A view that writes the cursors it sets into the record, instead of setting them: a real
    /// cursor needs the screen.
    private func makeViewRecordingCursors(crosshair: Bool = true) -> (SelectionEventView, Cursors) {
        let (view, _) = makeView(crosshair: crosshair)
        let cursors = Cursors()
        view.applyCursor = { cursors.set.append($0) }
        return (view, cursors)
    }

    // A cursor set before the app is in front is lost, so one that is set with every event is the
    // one that is there when the app has become the one in front.
    @Test("every move, press and drag sets the crosshair again")
    func crosshairWithEveryEvent() {
        let (view, cursors) = makeViewRecordingCursors()

        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 120, y: 80)))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 150, y: 90)))

        #expect(cursors.set.count == 3)
        #expect(cursors.set.allSatisfy { $0 === NSCursor.crosshair })
    }

    @Test("the cursor update sets the crosshair as well")
    func cursorUpdateSetsTheCrosshair() {
        let (view, cursors) = makeViewRecordingCursors()

        view.cursorUpdate(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))

        #expect(cursors.set.count == 1)
        #expect(cursors.set.allSatisfy { $0 === NSCursor.crosshair })
    }

    @Test("a view for window mode sets no cursor, for only the app in front may")
    func noCursorInWindowMode() {
        let (view, cursors) = makeViewRecordingCursors(crosshair: false)

        view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 120, y: 80)))
        view.mouseDown(with: mouse(.leftMouseDown, at: NSPoint(x: 120, y: 80)))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 150, y: 90)))
        view.keepCrosshair()

        #expect(cursors.set.isEmpty)
    }

    @Test("the crosshair is set again each time the app becomes the one in front")
    func crosshairWhenTheAppBecomesActive() {
        let center = NotificationCenter()
        let (view, cursors) = makeViewRecordingCursors()
        view.watchActivation(in: center, queue: nil)

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(cursors.set.count == 1)
        #expect(cursors.set.allSatisfy { $0 === NSCursor.crosshair })

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(cursors.set.count == 2)
    }

    @Test("a view that stopped watching leaves the cursor alone when the app becomes active")
    func stoppedWatchingSetsNothing() {
        let center = NotificationCenter()
        let (view, cursors) = makeViewRecordingCursors()
        view.watchActivation(in: center, queue: nil)
        view.stopWatchingActivation()

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(cursors.set.isEmpty)
        // Stopping what is not running does nothing.
        view.stopWatchingActivation()
    }

    @Test("watching again replaces the watch, so one activation sets the crosshair once")
    func watchingAgainReplaces() {
        let center = NotificationCenter()
        let (view, cursors) = makeViewRecordingCursors()
        view.watchActivation(in: center, queue: nil)
        view.watchActivation(in: center, queue: nil)

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(cursors.set.count == 1)
    }

    @Test("a view for window mode does not watch the activation: it takes no observer")
    func windowModeDoesNotWatch() {
        let center = CountingCenter()
        let (view, cursors) = makeViewRecordingCursors(crosshair: false)
        view.watchActivation(in: center, queue: nil)

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(center.observers == 0)
        #expect(cursors.set.isEmpty)
    }

    @Test("a view that is gone does not set anything when the app becomes active")
    func goneViewSetsNothing() {
        let center = NotificationCenter()
        let cursors = Cursors()
        do {
            let view = SelectionEventView(
                size: Self.size, displayOrigin: .zero, showsCrosshair: true)
            view.applyCursor = { cursors.set.append($0) }
            view.watchActivation(in: center, queue: nil)
        }

        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        #expect(cursors.set.isEmpty)
    }

    /// A center that counts the observers in it, to see that none is left behind.
    private final class CountingCenter: NotificationCenter, @unchecked Sendable {
        nonisolated(unsafe) private(set) var observers = 0

        override func addObserver(
            forName name: NSNotification.Name?, object obj: Any?, queue: OperationQueue?,
            using block: @escaping @Sendable (Notification) -> Void
        ) -> any NSObjectProtocol {
            observers += 1
            return super.addObserver(forName: name, object: obj, queue: queue, using: block)
        }

        override func removeObserver(_ observer: Any) {
            observers -= 1
            super.removeObserver(observer)
        }
    }

    @Test("the observer goes out of the center when the watch ends, or the view goes away")
    func watchEndsWithItsObserver() {
        let center = CountingCenter()
        let (view, _) = makeViewRecordingCursors()
        view.watchActivation(in: center, queue: nil)
        #expect(center.observers == 1)

        view.stopWatchingActivation()
        #expect(center.observers == 0)

        // Watching again replaces the watch: one observer, not two.
        view.watchActivation(in: center, queue: nil)
        view.watchActivation(in: center, queue: nil)
        #expect(center.observers == 1)

        do {
            let other = SelectionEventView(
                size: Self.size, displayOrigin: .zero, showsCrosshair: true)
            other.watchActivation(in: center, queue: nil)
            withExtendedLifetime(other) { #expect(center.observers == 2) }
        }
        #expect(center.observers == 1)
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

    @Test("the tracking area sends moves in any state of the app and keeps itself current")
    func trackingArea() {
        let (view, _) = makeView()

        view.updateTrackingAreas()
        view.updateTrackingAreas()

        #expect(view.trackingAreas.count == 1)
        let options = view.trackingAreas.first?.options ?? []
        #expect(options.contains(.mouseMoved))
        #expect(options.contains(.activeAlways))
        #expect(options.contains(.inVisibleRect))
        #expect(options.contains(.cursorUpdate))
    }
}
