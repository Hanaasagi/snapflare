import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The step counter in the editor (M12.3, F-005): a press puts a marker down, the digit counts up
/// from the markers already there (it is worked out, not stored), and undo, delete, paste and
/// renumbering all keep it consistent.
@MainActor
@Suite("EditorStateStep")
struct EditorStateStepTests {
    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func place(_ state: EditorState, at point: CGPoint) {
        state.pointerDown(at: point)
        state.pointerUp(at: point, constrained: false)
    }

    private func select(_ state: EditorState, at point: CGPoint) {
        state.selectTool(.select)
        state.pointerDown(at: point)
        state.pointerUp(at: point, constrained: false)
    }

    @Test("a press puts a draft down at once; a click commits a plain marker, selected")
    func click() throws {
        let state = state()
        state.selectTool(.step)
        state.pointerDown(at: pt(100, 100))
        #expect(state.draft?.kind == .step)
        #expect(state.draft?.number == 1)
        state.pointerUp(at: pt(100, 100), constrained: false)
        let made = try #require(state.annotations.last)
        #expect(made.kind == .step)
        #expect(made.number == 1)
        #expect(made.start == made.end)
        #expect(state.selection == made.id)
    }

    @Test("consecutive clicks count up, and the tool stays on")
    func countUp() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        place(state, at: pt(150, 50))
        #expect(state.annotations.map(\.number) == [1, 2, 3])
        #expect(state.nextStepNumber == 4)
        #expect(state.tool == .step)
    }

    @Test("a drag pulls an arrow out, and the digit is fixed when the press begins")
    func drag() throws {
        let state = state()
        state.selectTool(.step)
        state.pointerDown(at: pt(50, 50))
        state.pointerDragged(to: pt(120, 50), constrained: false)
        #expect(state.draft?.number == 1)
        state.pointerUp(at: pt(120, 50), constrained: false)
        let made = try #require(state.annotations.last)
        #expect(made.end == pt(120, 50))
        #expect(made.number == 1)
    }

    @Test("undo takes the number back; redo restores it")
    func undoRedo() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        #expect(state.nextStepNumber == 3)
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.nextStepNumber == 2)
        state.redo()
        #expect(state.nextStepNumber == 3)
    }

    @Test("deleting the last marker reuses its number")
    func deleteLast() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        place(state, at: pt(150, 50))
        // The last one (3) is still selected.
        state.deleteSelection()
        #expect(state.nextStepNumber == 3)
        place(state, at: pt(200, 50))
        #expect(state.annotations.last?.number == 3)
    }

    @Test("deleting a middle marker does not renumber the rest")
    func deleteMiddle() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        place(state, at: pt(150, 50))
        select(state, at: pt(100, 50))
        state.deleteSelection()
        #expect(state.annotations.map(\.number) == [1, 3])
        #expect(state.nextStepNumber == 4)
    }

    @Test("deleting them all starts again at 1")
    func deleteAll() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        state.deleteSelection()
        select(state, at: pt(50, 50))
        state.deleteSelection()
        #expect(state.nextStepNumber == 1)
    }

    @Test("a paste keeps the number and the next counts past the largest")
    func paste() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        place(state, at: pt(100, 50))
        place(state, at: pt(150, 50))
        state.copySelection()
        state.paste()
        #expect(state.annotations.last?.number == 3)
        #expect(state.nextStepNumber == 4)
    }

    @Test("renumbering is one step of the history and counts past the new number")
    func renumber() throws {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        state.setStepNumber(5)
        #expect(state.annotations.last?.number == 5)
        #expect(state.nextStepNumber == 6)
        state.undo()
        #expect(state.annotations.last?.number == 1)
        #expect(state.nextStepNumber == 2)
    }

    @Test("the number cannot go below 1, and renumbering to the same digit is no step")
    func renumberGuards() {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(50, 50))
        state.setStepNumber(0)
        #expect(state.annotations.last?.number == 1)
        state.setStepNumber(1)
        // The only step is the placement: undoing takes the marker away, not a renumbering.
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("the size is the diameter in points, remembered for the next marker")
    func size() throws {
        let state = state()
        state.selectTool(.step)
        place(state, at: pt(100, 100))
        state.setStepSize(.large)
        let made = try #require(state.annotations.last)
        #expect(made.style.stepSize == .large)
        #expect(made.box.width == 40)
        #expect(state.toolStyle(of: .step).stepSize == .large)
        // A continuous size, not only the presets.
        state.setStepSize(StepSize(points: 55))
        #expect(try #require(state.annotations.last).box.width == 55)
    }

    @Test("Esc cancels the draft and leaves nothing")
    func escape() {
        let state = state()
        state.selectTool(.step)
        state.pointerDown(at: pt(100, 100))
        state.escape()
        #expect(state.annotations.isEmpty)
        #expect(state.draft == nil)
    }
}
