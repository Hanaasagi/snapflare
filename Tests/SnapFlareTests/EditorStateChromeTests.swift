import Combine
import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What the mouse and the keys do with the frame, the handles and the edges of a selected
/// annotation, and with the marks of the crop (M10.7): which handle is the active one, what a
/// press takes hold of first, that nothing jumps under the mouse, what ⇧ and ⌥ do, the handle of
/// a text, and the arrow keys. The geometry itself is in `ObjectChromeTests`, `FrameChromeTests`
/// and `BoxResizingTests`.
///
/// The rectangle that most of it is about is from (100, 100) to (240, 180), drawn with the usual
/// 4-point line: what is painted is from (98, 98) to (242, 182), and the frame, 4 points further
/// out, from (94, 94) to (246, 186). Its handles are on the corners of the frame.
@MainActor
@Suite("EditorStateChrome")
struct EditorStateChromeTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state(now: @escaping () -> Date = Date.init) -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600),
            now: now)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// Presses at `from`, drags through the middle and lets go at `to`, with the keys held.
    private func drag(
        _ state: EditorState, from: CGPoint, to: CGPoint, constrained: Bool = false,
        centered: Bool = false
    ) {
        state.pointerDown(at: from)
        state.pointerDragged(
            to: point((from.x + to.x) / 2, (from.y + to.y) / 2), constrained: constrained,
            centered: centered)
        state.pointerDragged(to: to, constrained: constrained, centered: centered)
        state.pointerUp(at: to, constrained: constrained, centered: centered)
    }

    /// Draws with `tool` and leaves the annotation selected, with the tool still on.
    private func draw(
        _ state: EditorState, _ tool: EditorTool, from: CGPoint, to: CGPoint, filled: Bool = false
    ) {
        state.selectTool(tool)
        state.setFilled(filled)
        drag(state, from: from, to: to)
    }

    private func rectangle(_ state: EditorState) -> EditorState {
        draw(state, .rectangle, from: point(100, 100), to: point(240, 180))
        return state
    }

    private func only(_ state: EditorState) throws -> Annotation {
        try #require(state.annotations.last)
    }

    // MARK: The handle that is active

    @Test("the mouse on a handle makes it the active one, and off it, none")
    func hover() {
        let state = rectangle(state())
        var changes = 0
        let listening = state.activeHandleChanges.sink { changes += 1 }

        state.pointerMoved(to: point(94, 94))
        #expect(state.activeHandle == .topLeft)
        #expect(!state.isPressingHandle)
        #expect(changes == 1)
        // Still on it: nothing changes, so nothing is drawn again.
        state.pointerMoved(to: point(96, 92))
        #expect(changes == 1)

        state.pointerMoved(to: point(246, 186))
        #expect(state.activeHandle == .bottomRight)
        #expect(changes == 2)

        state.pointerMoved(to: point(170, 140))
        #expect(state.activeHandle == nil)
        #expect(changes == 3)

        state.pointerMoved(to: point(94, 186))
        state.pointerLeft()
        #expect(state.activeHandle == nil)
        #expect(changes == 5)
        withExtendedLifetime(listening) {}
    }

    @Test("an edge is not drawn, so the mouse over it makes no handle active")
    func edgesAreNotActive() {
        let state = rectangle(state())
        state.pointerMoved(to: point(170, 94))
        #expect(state.activeHandle == nil)
        state.pointerMoved(to: point(94, 140))
        #expect(state.activeHandle == nil)
    }

    @Test("the handle that the mouse was on is let go of when the selection changes without it")
    func selectionChangesLetGoOfTheHandle() {
        let state = rectangle(state())
        state.pointerMoved(to: point(94, 94))
        #expect(state.activeHandle == .topLeft)

        // A paste selects the copy, 20 points off to the bottom right: its handles are not
        // under the mouse, though the mouse has not moved.
        state.copySelection()
        state.paste()
        #expect(state.selection != nil)
        #expect(state.activeHandle == nil)

        // The mouse on a corner of the copy, and then Esc, which takes the selection off.
        state.pointerMoved(to: point(114, 114))
        #expect(state.activeHandle == .topLeft)
        state.escape()
        #expect(state.selection == nil)
        #expect(state.activeHandle == nil)
    }

    @Test("a handle that is pressed is active and pressed until the mouse goes up")
    func press() {
        let state = rectangle(state())
        state.pointerDown(at: point(246, 186))
        #expect(state.activeHandle == .bottomRight)
        #expect(state.isPressingHandle)

        // The mouse goes far from where the handle was: it is still the one that is pressed.
        state.pointerDragged(to: point(300, 250), constrained: false)
        #expect(state.activeHandle == .bottomRight)
        #expect(state.isPressingHandle)

        state.pointerUp(at: point(300, 250), constrained: false)
        #expect(!state.isPressingHandle)
    }

    @Test("Esc in the middle of a pull lets go of the handle too")
    func escapeLetsGo() throws {
        let state = rectangle(state())
        let original = try only(state)
        state.pointerDown(at: point(246, 186))
        state.pointerDragged(to: point(300, 250), constrained: false)
        state.escape()
        #expect(try only(state) == original)
        #expect(!state.isPressingHandle)
        #expect(state.activeHandle == nil)
    }

    @Test("a press on an edge is not a handle that is pressed: only the cursor knows the edge")
    func pressOnAnEdge() {
        let state = rectangle(state())
        state.pointerDown(at: point(170, 94))
        #expect(!state.isPressingHandle)
        #expect(state.activeHandle == nil)
        state.pointerUp(at: point(170, 94), constrained: false)
    }

    @Test("the mouse moving does nothing while a drag is going on, or a copy is being made")
    func hoverIsIgnored() {
        let state = rectangle(state())
        // The mouse let go of the rectangle's corner on its handle: it is active until it leaves.
        #expect(state.activeHandle == .bottomRight)
        state.beginExport()
        state.pointerMoved(to: point(10, 10))
        #expect(state.activeHandle == .bottomRight)
        state.pointerLeft()
        #expect(state.activeHandle == nil)
    }

    @Test("the handle of the crop selection is the active one when the mouse is on its mark")
    func cropHover() {
        let state = state()
        state.selectTool(.crop)
        drag(state, from: point(100, 100), to: point(300, 200))
        #expect(state.cropSelection == CGRect(x: 100, y: 100, width: 200, height: 100))

        state.pointerMoved(to: point(98, 98))
        #expect(state.activeHandle == .topLeft)
        state.pointerMoved(to: point(302, 150))
        #expect(state.activeHandle == .right)
        // Inside, and away from the marks: the hand, and no handle.
        state.pointerMoved(to: point(200, 150))
        #expect(state.activeHandle == nil)

        state.pointerDown(at: point(300, 100))
        #expect(state.activeHandle == .topRight)
        #expect(state.isPressingHandle)
        state.pointerUp(at: point(300, 100), constrained: false)
        #expect(!state.isPressingHandle)
    }

    // MARK: What a press takes hold of

    @Test("the handle of the selected annotation comes before what is under it")
    func handleBeforeTheBody() throws {
        let state = state()
        // A solid square under the top left corner of the frame of the rectangle.
        draw(state, .rectangle, from: point(80, 80), to: point(110, 110), filled: true)
        draw(state, .rectangle, from: point(100, 100), to: point(240, 180))
        let selected = try only(state)

        drag(state, from: point(94, 94), to: point(84, 84))
        #expect(state.annotations.count == 2)
        // The handle was 6 points from the corner of the rectangle each way, and keeps that.
        #expect(try only(state).start == point(90, 90))
        #expect(try only(state).id == selected.id)
        #expect(state.annotations.first?.start == point(80, 80))
    }

    @Test("an edge is taken from the strip outside the line, and the edge moves, nothing else")
    func edge() throws {
        let state = rectangle(state())
        // The strip is from 90 to 98 above the rectangle, and the top is 6 points under the mouse.
        drag(state, from: point(170, 94), to: point(170, 84))
        let pulled = try only(state)
        #expect(pulled.start == point(100, 90))
        #expect(pulled.end == point(240, 180))
        #expect(state.annotations.count == 1)

        state.undo()
        #expect(try only(state).start == point(100, 100))
    }

    @Test("a press on the line itself is not on an edge: it carries the rectangle")
    func lineIsNotAnEdge() throws {
        let state = rectangle(state())
        state.selectTool(.select)
        // 98 is where the line begins: the strip ends there, and 99 is on the line.
        drag(state, from: point(170, 99), to: point(180, 99))
        let moved = try only(state)
        #expect(moved.start == point(110, 100))
        #expect(moved.end == point(250, 180))
    }

    @Test("the corner of the rectangle stays as far from the mouse as it was when it was pressed")
    func nothingJumps() throws {
        let state = rectangle(state())
        // 3 points off the middle of the handle, which is at (94, 94).
        drag(state, from: point(97, 97), to: point(117, 107))
        let pulled = try #require(state.annotations.last)
        // The mouse moved by (20, 10), and the corner with it, from (100, 100).
        #expect(pulled.start == point(120, 110))
        #expect(pulled.end == point(240, 180))
    }

    @Test("a handle pulled is one step of the history")
    func oneStep() throws {
        let state = rectangle(state())
        drag(state, from: point(246, 186), to: point(300, 250))
        #expect(try only(state).end == point(294, 244))
        state.undo()
        #expect(try only(state).end == point(240, 180))
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("with nothing selected there is nothing to take hold of from outside")
    func nothingSelected() {
        let state = state()
        #expect(state.chromeGrab(at: point(94, 94)) == nil)
        let selected = rectangle(state)
        #expect(selected.chromeGrab(at: point(94, 94)) == .handle(.topLeft))
        #expect(selected.chromeGrab(at: point(170, 94)) == .edge(.top))
        #expect(selected.chromeGrab(at: point(170, 140)) == nil)
        selected.escape()
        #expect(selected.chromeGrab(at: point(94, 94)) == nil)
    }

    @Test("an annotation that is under the mouse is found where a press would take it")
    func body() throws {
        let state = rectangle(state())
        let drawn = try only(state)
        // On the line, and 5 points off it, which is within the reach of 6; not in the middle of
        // a rectangle that is not solid.
        #expect(state.annotationBody(at: point(170, 100))?.id == drawn.id)
        #expect(state.annotationBody(at: point(170, 107))?.id == drawn.id)
        #expect(state.annotationBody(at: point(170, 140)) == nil)
        #expect(state.annotationBody(at: point(10, 10)) == nil)
    }

    // MARK: The keys

    @Test("⌥ pulls a corner from the middle: the opposite corner goes the other way")
    func option() throws {
        let state = rectangle(state())
        // The handle is 6 from the corner each way, and the middle is at (170, 140).
        drag(state, from: point(246, 186), to: point(266, 196), centered: true)
        let pulled = try only(state)
        #expect(pulled.start == point(80, 90))
        #expect(pulled.end == point(260, 190))
    }

    @Test("⇧ keeps the proportions that the rectangle had")
    func shift() throws {
        let state = rectangle(state())
        drag(state, from: point(246, 186), to: point(316, 206), constrained: true)
        let pulled = try only(state)
        #expect(pulled.start == point(100, 100))
        let box = pulled.box
        #expect(abs(box.width / box.height - 140.0 / 80.0) < 0.001)
        #expect(box.width > 140)
    }

    @Test("⌥ is for a handle only: a new rectangle is drawn from its corner with it too")
    func optionDoesNotChangeADrawing() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100), centered: true)
        let drawn = try only(state)
        #expect(drawn.start == point(50, 50))
        #expect(drawn.end == point(150, 100))
    }

    @Test("⇧ on the end of a line puts it on a multiple of 45° from the other end")
    func lineSnapsToAngles() throws {
        let state = state()
        draw(state, .line, from: point(100, 100), to: point(200, 130))
        #expect(state.annotations.count == 1)
        // The end is the handle: the mouse is exactly on it.
        drag(state, from: point(200, 130), to: point(250, 160), constrained: true)
        let pulled = try only(state)
        #expect(pulled.start == point(100, 100))
        // 21.8° is nearest 0°: the line is level.
        #expect(abs(pulled.end.y - 100) < 0.001)
        #expect(pulled.end.x > 200)
    }

    @Test("⌥ on the end of a line moves the other end the other way")
    func lineFromTheMiddle() throws {
        let state = state()
        draw(state, .line, from: point(100, 100), to: point(200, 100))
        drag(state, from: point(200, 100), to: point(230, 100), centered: true)
        let pulled = try only(state)
        #expect(pulled.end == point(230, 100))
        #expect(pulled.start == point(70, 100))
    }

    // MARK: The size of a text

    /// A text that is done, at (50, 40), selected.
    private func text(in state: EditorState) throws -> Annotation {
        state.selectTool(.text)
        state.pointerDown(at: point(50, 40))
        state.pointerUp(at: point(50, 40), constrained: false)
        state.textChanged(to: "Hello")
        state.endTextEditing()
        let text = try only(state)
        #expect(state.selection == text.id)
        #expect(text.style.textSize == .pt24)
        return text
    }

    @Test(
        "the handle of a text gives it another size: twice as far from its corner is twice as large"
    )
    func textSize() throws {
        let state = state()
        let text = try text(in: state)
        let box = text.box
        // The handle is on the corner of the frame, 2 points from the corner of the box.
        let press = point(box.maxX + 2, box.maxY + 2)
        #expect(state.chromeGrab(at: press) == .handle(.textSize))
        // Twice as far from the top left corner as the bottom right was, as the box was: 48.
        let target = point(box.minX + 2 * box.width, box.minY + 2 * box.height)
        drag(state, from: press, to: point(target.x + 2, target.y + 2))

        let sized = try only(state)
        #expect(sized.style.textSize == .pt48)
        #expect(sized.start == text.start)
        #expect(sized.box.width > box.width * 1.5)
        // What the next text is set in, as with the size on the bar.
        #expect(state.toolStyle(of: .text).textSize == .pt48)

        state.undo()
        #expect(try only(state).style.textSize == .pt24)
    }

    @Test("the size of a text follows the mouse while it is pulled, and Esc gives it back")
    func textSizeEscape() throws {
        let state = state()
        let text = try text(in: state)
        let box = text.box
        let press = point(box.maxX + 2, box.maxY + 2)
        state.pointerDown(at: press)
        #expect(state.activeHandle == .textSize)
        #expect(state.isPressingHandle)
        // Half as far: 12.
        state.pointerDragged(
            to: point(box.minX + box.width / 2 + 2, box.minY + box.height / 2 + 2),
            constrained: false)
        #expect(try only(state).style.textSize == .pt12)

        state.escape()
        #expect(try only(state) == text)
        #expect(!state.isPressingHandle)
        #expect(state.toolStyle(of: .text).textSize == .pt24)
    }

    // MARK: The arrow keys

    private final class Clock {
        var date = Date(timeIntervalSince1970: 1_000_000)
        func advance(_ seconds: TimeInterval) { date = date.addingTimeInterval(seconds) }
    }

    @Test("an arrow key moves the selected annotation, and does nothing with none selected")
    func nudge() throws {
        let state = state()
        #expect(!state.canNudge)
        #expect(!state.nudge(by: CGSize(width: 1, height: 0)))

        let selected = rectangle(state)
        #expect(selected.canNudge)
        #expect(selected.nudge(by: CGSize(width: 1, height: 0)))
        #expect(try only(selected).start == point(101, 100))
        #expect(selected.nudge(by: CGSize(width: 0, height: -10)))
        #expect(try only(selected).start == point(101, 90))
        #expect(try only(selected).end == point(241, 170))
    }

    @Test("presses that come soon after each other are one step of the history, others are not")
    func nudgeSteps() throws {
        let clock = Clock()
        let state = state(now: { clock.date })
        draw(state, .rectangle, from: point(100, 100), to: point(240, 180))
        let right = CGSize(width: 1, height: 0)

        state.nudge(by: right)
        clock.advance(0.5)
        state.nudge(by: right)
        clock.advance(0.5)
        state.nudge(by: right)
        #expect(try only(state).start == point(103, 100))
        // A longer wait: another step.
        clock.advance(2)
        state.nudge(by: right)
        #expect(try only(state).start == point(104, 100))

        state.undo()
        #expect(try only(state).start == point(103, 100))
        state.undo()
        #expect(try only(state).start == point(100, 100))
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("a press after an undo is a new step, however soon it comes")
    func nudgeAfterUndo() throws {
        let clock = Clock()
        let state = state(now: { clock.date })
        draw(state, .rectangle, from: point(100, 100), to: point(240, 180))
        let right = CGSize(width: 1, height: 0)

        state.nudge(by: right)
        state.undo()
        #expect(try only(state).start == point(100, 100))
        state.redo()
        clock.advance(0.1)
        state.nudge(by: right)
        #expect(try only(state).start == point(102, 100))
        state.undo()
        #expect(try only(state).start == point(101, 100))
    }

    @Test("another annotation is another step, however soon it comes")
    func nudgeAnother() throws {
        let clock = Clock()
        let state = state(now: { clock.date })
        draw(state, .rectangle, from: point(100, 100), to: point(240, 180))
        let first = try only(state)
        state.nudge(by: CGSize(width: 1, height: 0))
        draw(state, .ellipse, from: point(10, 10), to: point(60, 60))
        clock.advance(0.1)
        state.nudge(by: CGSize(width: 1, height: 0))

        state.undo()
        #expect(state.annotations.last?.start == point(10, 10))
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(try only(state).start == point(101, 100))
        #expect(try only(state).id == first.id)
    }

    @Test("an arrow key does not push an annotation out of the picture, and that is no step")
    func nudgeClamps() throws {
        let state = state()
        draw(state, .rectangle, from: point(0, 0), to: point(50, 50))
        #expect(!state.nudge(by: CGSize(width: -1, height: 0)))
        #expect(!state.nudge(by: CGSize(width: 0, height: -10)))
        #expect(try only(state).start == point(0, 0))
        state.undo()
        #expect(state.annotations.isEmpty)

        draw(state, .rectangle, from: point(350, 250), to: point(400, 300))
        // No room is left at the right, so nothing moves.
        #expect(!state.nudge(by: CGSize(width: 10, height: 0)))
        // Where 5 points of room are left, a move of 10 is shortened to them. The selection is
        // let go of first: a press by the handle of the rectangle that is selected would pull it.
        state.escape()
        draw(state, .rectangle, from: point(300, 100), to: point(395, 150))
        #expect(state.nudge(by: CGSize(width: 10, height: 0)))
        #expect(try only(state).end == point(400, 150))
    }

    @Test("with the crop tool it is the selection that an arrow key moves, as far as the picture")
    func nudgeCrop() {
        let state = state()
        state.selectTool(.crop)
        #expect(!state.canNudge)
        drag(state, from: point(100, 100), to: point(300, 200))
        #expect(state.canNudge)
        #expect(state.nudge(by: CGSize(width: 1, height: -1)))
        #expect(state.cropSelection == CGRect(x: 101, y: 99, width: 200, height: 100))
        #expect(state.nudge(by: CGSize(width: 0, height: -10)))
        #expect(state.cropSelection == CGRect(x: 101, y: 89, width: 200, height: 100))
        // At the edge of the picture, and no further.
        #expect(state.nudge(by: CGSize(width: 0, height: -1000)))
        #expect(state.cropSelection == CGRect(x: 101, y: 0, width: 200, height: 100))
        #expect(!state.nudge(by: CGSize(width: 0, height: -1)))
    }

    @Test("an arrow key is left for the text while it is typed, and for a copy that is going on")
    func nudgeWhileTyping() throws {
        let state = state()
        state.selectTool(.text)
        state.pointerDown(at: point(50, 40))
        state.pointerUp(at: point(50, 40), constrained: false)
        state.textChanged(to: "Hello")
        #expect(state.isEditingText)
        #expect(!state.canNudge)
        #expect(!state.nudge(by: CGSize(width: 1, height: 0)))
        state.endTextEditing()
        #expect(state.canNudge)
        state.beginExport()
        #expect(!state.canNudge)
        #expect(!state.nudge(by: CGSize(width: 1, height: 0)))
    }
}
