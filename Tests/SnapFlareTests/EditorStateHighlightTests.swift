import CoreGraphics
import Testing

@testable import SnapFlare

/// The highlighter in the editor (M12.7, F-005): a drag paints a band, ⇧ makes it straight, the
/// band is not selected afterwards, and its width is set on the card — for the one that is
/// selected, or for the next one.
@MainActor
@Suite("EditorStateHighlight")
struct EditorStateHighlightTests {
    private func makeState() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func drag(
        _ state: EditorState, from start: CGPoint, to end: CGPoint, constrained: Bool = false
    ) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: constrained)
        state.pointerUp(at: end, constrained: constrained)
    }

    @Test("a drag paints a band of the tool's ink, which is yellow, and does not select it")
    func draw() throws {
        let state = makeState()
        state.selectTool(.highlight)
        drag(state, from: point(20, 50), to: point(200, 50))
        let made = try #require(state.annotations.last)
        #expect(made.kind == .highlight)
        #expect(made.style.color == .yellow)
        #expect(made.style.highlightWidth == .medium)
        #expect(made.points.count >= 2)
        #expect(state.selectedAnnotation == nil)
        #expect(state.tool == .highlight)
        #expect(state.canUndo)
    }

    @Test("a press that does not go anywhere leaves nothing behind")
    func click() {
        let state = makeState()
        state.selectTool(.highlight)
        state.pointerDown(at: point(50, 50))
        state.pointerUp(at: point(50, 50), constrained: false)
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("with shift the band is straight; letting shift go brings the freehand path back")
    func straightAndBack() throws {
        let state = makeState()
        state.selectTool(.highlight)
        state.pointerDown(at: point(20, 50))
        state.pointerDragged(to: point(60, 60), constrained: false)
        state.pointerDragged(to: point(120, 45), constrained: false)
        state.pointerDragged(to: point(200, 55), constrained: true)
        let straight = try #require(state.draft)
        #expect(straight.points.count == 2)
        #expect(straight.points[0].y == straight.points[1].y)
        state.pointerDragged(to: point(240, 70), constrained: false)
        let freehand = try #require(state.draft)
        #expect(freehand.points.count > 2, "the points the mouse went by were kept")
        state.pointerUp(at: point(240, 70), constrained: false)
        #expect((state.annotations.last?.points.count ?? 0) > 2)
    }

    @Test("escape during the drag leaves nothing, and undo takes the band away")
    func escapeAndUndo() {
        let state = makeState()
        state.selectTool(.highlight)
        state.pointerDown(at: point(20, 50))
        state.pointerDragged(to: point(200, 50), constrained: false)
        state.escape()
        #expect(state.annotations.isEmpty)

        drag(state, from: point(20, 50), to: point(200, 50))
        #expect(state.annotations.count == 1)
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("the width set on the card is the next band's, or the selected one's")
    func width() throws {
        let state = makeState()
        state.selectTool(.highlight)
        state.setHighlightWidth(HighlightWidth(points: 32))
        drag(state, from: point(20, 50), to: point(200, 50))
        #expect(state.annotations.last?.style.highlightWidth.points == 32)

        // Take hold of it with the select tool and make it thinner: only this one changes.
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerUp(at: point(100, 50), constrained: false)
        #expect(state.selectedAnnotation?.kind == .highlight)
        state.setHighlightWidth(HighlightWidth(points: 14))
        #expect(state.annotations.last?.style.highlightWidth.points == 14)
        #expect(state.toolStyle(of: .highlight).highlightWidth.points == 14)

        state.selectTool(.highlight)
        drag(state, from: point(20, 150), to: point(200, 150))
        #expect(state.annotations.last?.style.highlightWidth.points == 14)
        #expect(state.annotations.first?.style.highlightWidth.points == 14)
    }

    @Test("the color set on the card is the ink of the next band")
    func color() {
        let state = makeState()
        state.selectTool(.highlight)
        state.setColor(.green)
        drag(state, from: point(20, 50), to: point(200, 50))
        #expect(state.annotations.last?.style.color == .green)
    }

    @Test("the cursor is the footprint of the band, as tall as the band is on the screen")
    func cursor() {
        let state = makeState()
        state.selectTool(.highlight)
        #expect(EditorCursor.at(point(50, 50), in: state) == .band(height: 20))
        state.setHighlightWidth(HighlightWidth(points: 32))
        #expect(EditorCursor.at(point(50, 50), in: state) == .band(height: 32))
    }

    @Test("with the select tool the band is carried as a whole")
    func move() throws {
        let state = makeState()
        state.selectTool(.highlight)
        drag(state, from: point(20, 50), to: point(200, 50))
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerDragged(to: point(120, 80), constrained: false)
        state.pointerUp(at: point(120, 80), constrained: false)
        let moved = try #require(state.annotations.last)
        #expect(moved.start == point(40, 80))
        #expect(moved.points.first == point(40, 80))
    }
}
