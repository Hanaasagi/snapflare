import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// Bending an arrow through the state, as the mouse does it (M11.11, F-005): the middle handle is
/// taken with whatever tool is on, nothing jumps under the mouse, ⇧ makes the arc symmetric,
/// letting go near the line makes it straight, an end takes the arc with it, Esc puts it back and
/// one drag is one step of the history. The rules themselves are in `ArrowBendingTests`.
@MainActor
@Suite("EditorStateBend")
struct EditorStateBendTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// An arrow from (50, 100) to (350, 100), selected, with the arrow tool still on.
    private func drawn() -> EditorState {
        let state = state()
        state.selectTool(.arrow)
        state.pointerDown(at: point(50, 100))
        state.pointerDragged(to: point(200, 100), constrained: false)
        state.pointerUp(at: point(350, 100), constrained: false)
        return state
    }

    private func drag(
        _ state: EditorState, from: CGPoint, to: CGPoint, constrained: Bool = false
    ) {
        state.pointerDown(at: from)
        state.pointerDragged(
            to: point((from.x + to.x) / 2, (from.y + to.y) / 2), constrained: constrained)
        state.pointerDragged(to: to, constrained: constrained)
        state.pointerUp(at: to, constrained: constrained)
    }

    private func only(_ state: EditorState) throws -> Annotation {
        try #require(state.annotations.last)
    }

    @Test("the middle of a new arrow is a handle, and dragging it bends the arrow")
    func bendThroughTheState() throws {
        let state = drawn()
        #expect(state.chromeGrab(at: point(200, 100)) == .handle(.bend))
        #expect(try only(state).bend == nil)
        drag(state, from: point(200, 100), to: point(200, 160))
        let bent = try only(state)
        #expect(bent.bend == point(200, 160))
        #expect(bent.start == point(50, 100))
        #expect(bent.end == point(350, 100))
        // The mouse is still on the handle it let go of.
        #expect(state.activeHandle == .bend)
        #expect(state.selection == bent.id)
    }

    @Test("the handle does not jump to the mouse: where it was pressed is kept")
    func grabOffset() throws {
        let state = drawn()
        // Pressed 8 across and 4 down from the middle, which is within its square of 20.
        drag(state, from: point(208, 104), to: point(208, 164))
        #expect(try only(state).bend == point(200, 160))
    }

    @Test("the handle is drawn larger under the mouse and filled while it is pressed")
    func activeHandle() {
        let state = drawn()
        state.pointerMoved(to: point(200, 100))
        #expect(state.activeHandle == .bend)
        #expect(!state.isPressingHandle)
        state.pointerDown(at: point(200, 100))
        #expect(state.activeHandle == .bend)
        #expect(state.isPressingHandle)
        state.pointerDragged(to: point(200, 160), constrained: false)
        state.pointerUp(at: point(200, 160), constrained: false)
        #expect(state.activeHandle == .bend)
        #expect(!state.isPressingHandle)
        state.pointerLeft()
        #expect(state.activeHandle == nil)
    }

    @Test("letting go near the line makes the arrow straight again")
    func backToStraight() throws {
        let state = drawn()
        drag(state, from: point(200, 100), to: point(200, 160))
        #expect(try only(state).bend != nil)
        drag(state, from: point(200, 160), to: point(200, 102))
        #expect(try only(state).bend == nil)
    }

    @Test("with shift the arc is the same on both sides")
    func symmetric() throws {
        let state = drawn()
        drag(state, from: point(200, 100), to: point(300, 160), constrained: true)
        #expect(try only(state).bend == point(200, 160))
    }

    @Test("dragging an end changes the arc: the control point stays where it was")
    func endReshapesTheArc() throws {
        let state = drawn()
        drag(state, from: point(200, 100), to: point(200, 160))
        drag(state, from: point(350, 100), to: point(200, 100))
        let moved = try only(state)
        #expect(moved.end == point(200, 100))
        #expect(moved.bend == point(200, 160))
        // The chord is half as long and the control point has not moved, so the arc is deeper for
        // it: this is the second way of shaping the curve.
        let curve = try #require(moved.curve)
        #expect(curve.point(at: 0.5) == point(162.5, 130))
    }

    @Test("Esc during the drag puts the arrow back, and one drag is one step of the history")
    func escapeAndHistory() throws {
        let state = drawn()
        state.pointerDown(at: point(200, 100))
        state.pointerDragged(to: point(200, 160), constrained: false)
        #expect(try only(state).bend == point(200, 160))
        state.escape()
        #expect(try only(state).bend == nil)

        drag(state, from: point(200, 100), to: point(200, 160))
        #expect(try only(state).bend == point(200, 160))
        state.undo()
        #expect(try only(state).bend == nil)
        state.redo()
        #expect(try only(state).bend == point(200, 160))
    }

    @Test("a copy of a bent arrow keeps its bend, and the arrow keys move it whole")
    func copyAndNudge() throws {
        let state = drawn()
        drag(state, from: point(200, 100), to: point(200, 160))
        state.copySelection()
        state.paste()
        let pasted = try only(state)
        #expect(pasted.bend != nil)
        #expect(pasted.bend != point(200, 160))
        #expect(state.nudge(by: CGSize(width: 1, height: 0)))
        let nudged = try only(state)
        #expect(nudged.bend == CGPoint(x: pasted.bend!.x + 1, y: pasted.bend!.y))
    }

    @Test("the arc is not bounded by the picture: the handle goes where the mouse goes")
    func bendBeyondThePicture() throws {
        let state = drawn()
        // The image is 300 tall; the mouse goes to 420, well outside it.
        drag(state, from: point(200, 100), to: point(200, 420))
        let bent = try only(state)
        #expect(bent.bend == point(200, 420))
        let curve = try #require(bent.curve)
        #expect(curve.point(at: 0.5) == point(200, 260))
        // And past the ends along the line, which makes a hook.
        let state2 = drawn()
        drag(state2, from: point(200, 100), to: point(600, 160))
        #expect(try only(state2).bend == point(600, 160))
    }

    @Test("a line has no middle handle: the press there takes the line itself")
    func lineHasNoHandle() throws {
        let state = state()
        state.selectTool(.line)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(350, 100), constrained: false)
        #expect(state.chromeGrab(at: point(200, 100)) == nil)
        // With the select tool a press on it takes the line itself: it moves, it does not bend.
        state.selectTool(.select)
        drag(state, from: point(200, 100), to: point(200, 160))
        let line = try only(state)
        #expect(line.kind == .line)
        #expect(line.bend == nil)
        // It moved instead: the whole line, 60 down.
        #expect(line.start == point(50, 160))
        #expect(line.end == point(350, 160))
    }

    @Test("at 200% the handle is still taken in 20 points of the screen")
    func zoomed() throws {
        let state = drawn()
        state.userZoomed(to: 2)
        // Ten points of the screen are five of the image.
        #expect(state.chromeGrab(at: point(204.9, 100)) == .handle(.bend))
        #expect(state.chromeGrab(at: point(205.1, 100)) == nil)
        // Letting go two image points from the line is four of the screen: straight again.
        drag(state, from: point(200, 100), to: point(200, 130))
        #expect(try only(state).bend != nil)
        drag(state, from: point(200, 130), to: point(200, 101))
        #expect(try only(state).bend == nil)
    }
}
