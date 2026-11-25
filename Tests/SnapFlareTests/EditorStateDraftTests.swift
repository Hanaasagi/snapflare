import Combine
import CoreGraphics
import Testing

@testable import SnapFlare

/// The draft of the drag in progress changes with every move of the mouse. The bars show nothing
/// of it, so it does not wake them: the state says so on its own, for the canvas, which draws the
/// part of the picture that changed and no more (F-005).
@MainActor
@Suite("EditorStateDraft")
struct EditorStateDraftTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func makeState() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 500, height: 400))
    }

    /// Drags with `tool` from (50, 50) in steps of 6 points to the right and 2 down.
    private func drag(_ state: EditorState, _ tool: EditorTool, steps: Int = 20) {
        state.selectTool(tool)
        state.pointerDown(at: point(50, 50))
        for step in 1...steps {
            state.pointerDragged(
                to: point(50 + CGFloat(step) * 6, 50 + CGFloat(step) * 2), constrained: false)
        }
    }

    @Test(
        "a drag does not wake what shows the state until the mouse is let go",
        arguments: [EditorTool.pen, .mosaic, .arrow, .rectangle, .ellipse])
    func quiet(tool: EditorTool) {
        let state = makeState()
        var woken = 0
        let subscription = state.objectWillChange.sink { woken += 1 }
        defer { subscription.cancel() }

        state.selectTool(tool)
        state.pointerDown(at: point(50, 50))
        let atTheStart = woken
        for step in 1...20 {
            state.pointerDragged(
                to: point(50 + CGFloat(step) * 6, 50 + CGFloat(step) * 2), constrained: false)
        }
        #expect(state.draft != nil)
        #expect(woken == atTheStart)

        state.pointerUp(at: point(170, 90), constrained: false)
        #expect(state.draft == nil)
        #expect(state.annotations.count == 1)
        #expect(woken > atTheStart)
    }

    @Test("every change of the draft is sent, with what it was and what it is")
    func sent() throws {
        let state = makeState()
        var changes: [EditorState.DraftChange] = []
        let subscription = state.draftChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        state.selectTool(.pen)
        state.pointerDown(at: point(50, 50))
        #expect(changes.isEmpty)

        // A point short of a stroke is no draft yet, so nothing changes.
        state.pointerDragged(to: point(51, 50), constrained: false)
        #expect(changes.isEmpty)

        state.pointerDragged(to: point(60, 50), constrained: false)
        let first = try #require(changes.last)
        #expect(first.before == nil)
        #expect(first.after?.points.count == 3)

        state.pointerDragged(to: point(70, 55), constrained: false)
        let second = try #require(changes.last)
        #expect(second.before == first.after)
        #expect(second.after?.points.count == 4)

        state.pointerUp(at: point(80, 60), constrained: false)
        let last = try #require(changes.last)
        #expect(last.before?.points.count == 5)
        #expect(last.after == nil)
        #expect(state.draft == nil)
    }

    @Test("the draft that is given up is sent as gone")
    func escape() throws {
        let state = makeState()
        var changes: [EditorState.DraftChange] = []
        let subscription = state.draftChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        drag(state, .rectangle)
        let before = try #require(state.draft)
        state.escape()
        #expect(state.draft == nil)
        let last = try #require(changes.last)
        #expect(last.before == before)
        #expect(last.after == nil)
    }

    @Test("no draft, and none before, is not a change")
    func noChange() {
        let state = makeState()
        var count = 0
        let subscription = state.draftChanges.sink { _ in count += 1 }
        defer { subscription.cancel() }

        // A click: the drag is too short for anything to be made.
        state.selectTool(.rectangle)
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(51, 51), constrained: false)
        state.pointerUp(at: point(51, 51), constrained: false)
        #expect(state.draft == nil)
        #expect(count == 0)
    }
}
