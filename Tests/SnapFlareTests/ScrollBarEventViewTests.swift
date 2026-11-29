import AppKit
import Testing

@testable import SnapFlare

/// The mouse handling of the control bar, with synthesized events on a view that is in no window:
/// a window would make the test process a foreground app. What these tests cannot reach, the
/// tracking of a real window and clicks on a panel that is not the key one, is for the L4 steps
/// of F-101.
@MainActor
@Suite("ScrollBarEventView")
struct ScrollBarEventViewTests {
    private typealias Button = ScrollBarGeometry.Button

    private final class Reports {
        var presses: [Button] = []
    }

    private struct Harness {
        let view: ScrollBarEventView
        let reports: Reports
    }

    private func harness(phase: ScrollPhase = .capturing) -> Harness {
        let reports = Reports()
        let view = ScrollBarEventView(display: ScrollDisplay(phase: phase, height: 1_200))
        view.onPress = { reports.presses.append($0) }
        view.locale = Locale(identifier: "en")
        return Harness(view: view, reports: reports)
    }

    /// The middle of `button`, in the coordinates of the bar.
    private func center(of button: Button) -> CGPoint {
        let frame = ScrollBarGeometry.frame(of: button)
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    /// An event of the mouse at `point` of the bar.
    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func click(_ h: Harness, from start: CGPoint, to end: CGPoint? = nil) {
        h.view.mouseDown(with: mouse(.leftMouseDown, at: start, in: h.view))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: end ?? start, in: h.view))
    }

    @Test("the view is as large as the bar, and has the origin of its geometry: the top left")
    func size() {
        let h = harness()

        #expect(h.view.frame.size == ScrollBarGeometry.size)
        #expect(h.view.isFlipped)
    }

    @Test("a click on a button is reported once, whichever button it is")
    func clicks() {
        for button in Button.allCases {
            let h = harness()

            click(h, from: center(of: button))

            #expect(h.reports.presses == [button])
        }
    }

    @Test("a press that is released on another button, or off the buttons, is not a click")
    func movedOff() {
        let h = harness()
        let elsewhere = CGPoint(x: 5, y: 5)

        click(h, from: center(of: .done), to: center(of: .cancel))
        click(h, from: center(of: .done), to: elsewhere)
        click(h, from: elsewhere, to: center(of: .done))

        #expect(h.reports.presses.isEmpty)
    }

    @Test("a click between the buttons or on the text is not a click on a button")
    func blankSpace() {
        let h = harness()
        let betweenTheButtons = CGPoint(
            x: (ScrollBarGeometry.frame(of: .cancel).maxX + ScrollBarGeometry.frame(of: .done).minX)
                / 2, y: ScrollBarGeometry.size.height / 2)

        click(h, from: betweenTheButtons)
        click(h, from: CGPoint(x: ScrollBarGeometry.textFrame.midX, y: 28))

        #expect(h.reports.presses.isEmpty)
    }

    @Test("the cursor on a button, and moving off it, change which button is hovered")
    func hover() {
        let h = harness()

        h.view.mouseMoved(with: mouse(.mouseMoved, at: center(of: .done), in: h.view))
        #expect(h.view.hovered == .done)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: center(of: .cancel), in: h.view))
        #expect(h.view.hovered == .cancel)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: CGPoint(x: 5, y: 5), in: h.view))
        #expect(h.view.hovered == nil)

        h.view.mouseEntered(with: mouse(.mouseMoved, at: center(of: .reselect), in: h.view))
        #expect(h.view.hovered == .reselect)
        h.view.mouseExited(with: mouse(.mouseMoved, at: CGPoint(x: -20, y: 5), in: h.view))
        #expect(h.view.hovered == nil)
    }

    @Test("a button is held down from the press to the release")
    func pressing() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .done), in: h.view))
        #expect(h.view.pressed == .done)
        #expect(h.reports.presses.isEmpty)

        h.view.mouseUp(with: mouse(.leftMouseUp, at: center(of: .done), in: h.view))
        #expect(h.view.pressed == nil)
        #expect(h.reports.presses == [.done])
    }

    @Test("dragging the cursor off a held button, and back, moves the hover and keeps the press")
    func dragging() {
        let h = harness()
        h.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .done), in: h.view))

        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: 5, y: 5), in: h.view))
        #expect(h.view.hovered == nil)
        #expect(h.view.pressed == .done)

        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: center(of: .done), in: h.view))
        #expect(h.view.hovered == .done)
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center(of: .done), in: h.view))
        #expect(h.reports.presses == [.done])
    }

    @Test("once Done is pressed only Cancel can be pressed, and the others are not hovered")
    func finishing() {
        let h = harness(phase: .finishing)

        for button in [Button.reselect, .done] {
            h.view.mouseMoved(with: mouse(.mouseMoved, at: center(of: button), in: h.view))
            #expect(h.view.hovered == nil)
            click(h, from: center(of: button))
        }
        #expect(h.reports.presses.isEmpty)

        click(h, from: center(of: .cancel))
        #expect(h.reports.presses == [.cancel])
    }

    @Test("a button held down when it stops being enabled is not pressed by the release")
    func disabledWhileHeld() {
        let h = harness()
        h.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .done), in: h.view))

        h.view.show(ScrollDisplay(phase: .finishing, height: 1_200))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center(of: .done), in: h.view))

        #expect(h.reports.presses.isEmpty)
    }

    @Test("a button that stops being enabled loses the cursor, and the press that is on it")
    func disabledLosesCursorAndPress() {
        let h = harness()
        h.view.mouseMoved(with: mouse(.mouseMoved, at: center(of: .done), in: h.view))
        #expect(h.view.hovered == .done)
        h.view.show(ScrollDisplay(phase: .finishing, height: 1_200))
        #expect(h.view.hovered == nil)

        let held = harness()
        held.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .reselect), in: held.view))
        #expect(held.view.pressed == .reselect)
        held.view.show(ScrollDisplay(phase: .finishing, height: 1_200))
        #expect(held.view.pressed == nil)
    }

    @Test("a press takes the cursor with it, even if the cursor was not seen on the button before")
    func pressTakesTheCursor() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .cancel), in: h.view))

        #expect(h.view.hovered == .cancel)
    }

    @Test("a button that is held down is drawn pressed only while the cursor is on it")
    func drawnPressed() {
        let h = harness()
        h.view.mouseDown(with: mouse(.leftMouseDown, at: center(of: .done), in: h.view))
        #expect(h.view.drawn.hovered == .done)
        #expect(h.view.drawn.pressed == .done)

        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: 5, y: 5), in: h.view))
        #expect(h.view.drawn.hovered == nil)
        #expect(h.view.drawn.pressed == nil)

        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: center(of: .done), in: h.view))
        #expect(h.view.drawn.pressed == .done)
    }

    @Test("an accessibility action on a button does what a click does, if the button is enabled")
    func accessibilityAction() {
        let h = harness()

        h.view.activate(.done)
        h.view.show(ScrollDisplay(phase: .finishing, height: 1_200))
        h.view.activate(.done)
        h.view.activate(.cancel)

        #expect(h.reports.presses == [.done, .cancel])
    }

    @Test("each button has a tooltip that says what it does, and the rest of the bar has none")
    func tooltips() {
        let h = harness()

        for button in Button.allCases {
            #expect(
                h.view.toolTip(at: center(of: button))
                    == ScrollText.help(for: button, locale: Locale(identifier: "en")))
        }
        #expect(h.view.toolTip(at: CGPoint(x: 5, y: 5)).isEmpty)
        #expect(h.view.toolTip(at: CGPoint(x: ScrollBarGeometry.textFrame.midX, y: 28)).isEmpty)

        h.view.locale = Locale(identifier: "zh-Hans")
        #expect(h.view.toolTip(at: center(of: .done)) == "结束并保存滚动截图")
    }

    @Test("the whole bar is the view's: a click on the first try, nothing outside")
    func hitTesting() {
        let h = harness()

        #expect(h.view.acceptsFirstMouse(for: nil))
        #expect(!h.view.mouseDownCanMoveWindow)
        #expect(h.view.hitTest(CGPoint(x: 240, y: 28)) === h.view)
        #expect(h.view.hitTest(CGPoint(x: 481, y: 28)) == nil)
        #expect(h.view.hitTest(CGPoint(x: 240, y: -1)) == nil)
    }
}
