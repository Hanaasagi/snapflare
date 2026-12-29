import CoreGraphics
import Testing

@testable import SnapFlare

@MainActor
@Suite("EditorState")
struct EditorStateTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// Presses at `from`, drags through the middle and lets go at `to`.
    private func drag(
        _ state: EditorState, from: CGPoint, to: CGPoint, constrained: Bool = false
    ) {
        state.pointerDown(at: from)
        state.pointerDragged(
            to: point((from.x + to.x) / 2, (from.y + to.y) / 2), constrained: constrained)
        state.pointerDragged(to: to, constrained: constrained)
        state.pointerUp(at: to, constrained: constrained)
    }

    private func click(_ state: EditorState, at location: CGPoint) {
        state.pointerDown(at: location)
        state.pointerUp(at: location, constrained: false)
    }

    // MARK: At the start

    @Test("the editor starts with the arrow, no annotations, nothing to undo, and the fit zoom")
    func start() {
        let state = state()
        #expect(state.tool == .arrow)
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        #expect(state.draft == nil)
        #expect(!state.canUndo && !state.canRedo)
        #expect(!state.hasAnnotations)
        #expect(!state.isBusy)
        #expect(state.attributes == .controls(kind: .arrow, style: AnnotationStyle()))
        #expect(state.zoom.mode == .fit)
        #expect(state.zoom.scale == 1)
    }

    // MARK: Drawing

    @Test("a drag with a drawing tool makes an annotation and selects it; the tool stays")
    func drawing() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))

        let arrow = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(arrow.kind == .arrow)
        #expect(arrow.start == point(50, 50))
        #expect(arrow.end == point(150, 100))
        #expect(state.selection == arrow.id)
        #expect(state.draft == nil)
        #expect(state.tool == .arrow)
        #expect(state.hasAnnotations)
        #expect(state.canUndo)
    }

    @Test("each drawing tool draws its own kind")
    func kinds() {
        let state = state()
        for tool in [EditorTool.rectangle, .ellipse, .arrow] {
            state.selectTool(tool)
            drag(state, from: point(20, 20), to: point(120, 90))
        }
        #expect(state.annotations.map(\.kind) == [.rectangle, .ellipse, .arrow])
        // Every one is a different annotation.
        #expect(Set(state.annotations.map(\.id)).count == 3)
    }

    @Test("the drawing is shown while the mouse is down, and is not there when it is only a click")
    func draft() {
        let state = state()
        state.pointerDown(at: point(50, 50))
        #expect(state.draft == nil)
        state.pointerDragged(to: point(51, 51), constrained: false)
        #expect(state.draft == nil)
        state.pointerDragged(to: point(150, 100), constrained: false)
        #expect(state.draft?.end == point(150, 100))
        #expect(state.annotations.isEmpty)
        // Back to where it began: no longer a drawing.
        state.pointerDragged(to: point(50, 50), constrained: false)
        #expect(state.draft == nil)
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.pointerUp(at: point(150, 100), constrained: false)
        #expect(state.draft == nil)
        #expect(state.annotations.count == 1)
    }

    @Test("a click with a drawing tool makes nothing, adds nothing to the history, and deselects")
    func clickDeselects() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        #expect(state.selection != nil)

        click(state, at: point(300, 250))
        #expect(state.annotations.count == 1)
        #expect(state.selection == nil)
        // One undo takes the arrow back: the click did not add a step.
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("with ⇧ a rectangle is a square")
    func constrained() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100), constrained: true)
        let square = try #require(state.annotations.first)
        #expect(square.start == point(50, 50))
        #expect(square.end == point(150, 150))
    }

    @Test("a drag outside the image draws only as far as the image goes")
    func insideTheImage() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(300, 200), to: point(900, 900))
        let rectangle = try #require(state.annotations.first)
        #expect(rectangle.end == point(400, 300))
    }

    // MARK: Selecting, moving, resizing

    @Test("with the selection tool a click selects the annotation under it, the top one first")
    func selecting() throws {
        let state = state()
        state.selectTool(.rectangle)
        state.setFilled(true)
        drag(state, from: point(50, 50), to: point(250, 200))
        drag(state, from: point(100, 80), to: point(300, 250))
        let (below, above) = (state.annotations[0], state.annotations[1])

        state.selectTool(.select)
        #expect(state.selection == nil)
        click(state, at: point(150, 120))  // in both
        #expect(state.selection == above.id)
        click(state, at: point(60, 60))  // only in the one below
        #expect(state.selection == below.id)
        click(state, at: point(380, 20))  // in neither
        #expect(state.selection == nil)
        // A click changes no annotation, and makes no step in the history.
        #expect(state.annotations == [below, above])
        state.undo()
        #expect(state.annotations == [below])
    }

    @Test("with the selection tool a drag moves the annotation, in one step of the history")
    func moving() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.selectTool(.select)

        drag(state, from: point(50, 75), to: point(80, 105))  // pressed on the left edge
        let moved = try #require(state.annotations.first)
        #expect(moved.start == point(80, 80))
        #expect(moved.end == point(180, 130))
        #expect(state.selection == moved.id)

        state.undo()
        #expect(state.annotations.first?.start == point(50, 50))
        #expect(state.annotations.first?.end == point(150, 100))
        state.redo()
        #expect(state.annotations.first == moved)
    }

    @Test("moving goes no further than the edge of the image")
    func movingStopsAtTheEdge() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.selectTool(.select)
        drag(state, from: point(50, 75), to: point(1050, 1075))
        let moved = try #require(state.annotations.first)
        #expect(moved.end == point(400, 300))
        #expect(moved.start == point(300, 250))
    }

    @Test("a handle of the selected annotation resizes it, whatever the tool")
    func resizing() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        // The tool is still the rectangle, and the annotation is selected: its corner is a handle.
        // The handle is on the corner of the frame, 6 points out from the corner of the
        // rectangle, and pulling it 50 points across and 60 down moves the corner as far.
        drag(state, from: point(156, 106), to: point(206, 166))

        #expect(state.annotations.count == 1)
        let resized = try #require(state.annotations.first)
        #expect(resized.start == point(50, 50))
        #expect(resized.end == point(200, 160))
        #expect(state.selection == resized.id)

        state.undo()
        #expect(state.annotations.first?.end == point(150, 100))
    }

    @Test("a handle is as far from the annotation, in the image, as the zoom makes it")
    func reachFollowsTheZoom() {
        // Fit at 50%: the mouse reaches 12 points of the image, not 6.
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 224, height: 174))
        #expect(state.zoom.scale == 0.5)
        drag(state, from: point(50, 50), to: point(250, 50))
        state.selectTool(.select)
        click(state, at: point(150, 60))  // 10 from the line, 8 from what is painted
        #expect(state.selection != nil)

        state.actualSize()
        click(state, at: point(300, 200))
        #expect(state.selection == nil)
        click(state, at: point(150, 60))
        #expect(state.selection == nil)
        click(state, at: point(150, 55))
        #expect(state.selection != nil)
    }

    @Test("a handle is as far from the corner, in the image, as the zoom makes it")
    func handleReachFollowsTheZoom() {
        // Fit at 50%: the mouse reaches 16 points of the image, not 8.
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 224, height: 174))
        #expect(state.zoom.scale == 0.5)
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        // The frame is 4 points of the screen from the line, which is 8 of the image, and the
        // line sticks out 2: its corner is at (160, 110). 12 points to the right of it is too
        // far for 8, near enough for 16. The corner of the rectangle keeps its distance from the
        // mouse: it is 22 across and 10 up from the press.
        drag(state, from: point(172, 110), to: point(222, 170))
        #expect(state.annotations.count == 1)
        #expect(state.annotations.first?.end == point(200, 160))

        // At 100% the mouse reaches 8 points, so the same distance draws a new rectangle: the
        // handle is now at (206, 166), and 12 to the right of it is not in reach.
        state.actualSize()
        drag(state, from: point(218, 166), to: point(260, 200))
        #expect(state.annotations.count == 2)
    }

    @Test("the mouse reaches an annotation from 6 points of the screen")
    func hitReachIsSixPoints() {
        let state = state()
        drag(state, from: point(50, 50), to: point(250, 50))
        state.selectTool(.select)

        // The line is 4 points wide: painted from y = 48 to y = 52.
        click(state, at: point(150, 57.5))  // 5.5 from the paint
        #expect(state.selection != nil)

        click(state, at: point(300, 200))
        #expect(state.selection == nil)
        click(state, at: point(150, 58.5))  // 6.5 from the paint
        #expect(state.selection == nil)
    }

    @Test("the mouse reaches a handle from 8 points of the screen")
    func handleReachIsEightPoints() {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))

        // The handle is on the corner of the frame, at (156, 106). 7.5 points to the right of it
        // the handle is taken hold of, and the corner of the rectangle, which was 13.5 across and
        // 6 up from the press, ends where that is from the mouse.
        drag(state, from: point(163.5, 106), to: point(213.5, 166))
        #expect(state.annotations.count == 1)
        #expect(state.annotations.first?.end == point(200, 160))

        // The handle is at (206, 166) now. 8.5 points to the right of it: not in reach, so this
        // draws.
        drag(state, from: point(214.5, 166), to: point(260, 200))
        #expect(state.annotations.count == 2)
    }

    // MARK: Esc

    @Test("Esc during a drawing drops it, and the mouse going up afterwards does nothing")
    func escapeDrawing() {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(150, 100), constrained: false)
        #expect(state.draft != nil)

        state.escape()
        #expect(state.draft == nil)
        #expect(state.annotations.isEmpty)
        state.pointerUp(at: point(150, 100), constrained: false)
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("Esc during a move puts the annotation back and leaves it selected")
    func escapeMoving() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        let original = try #require(state.annotations.first)
        state.selectTool(.select)

        state.pointerDown(at: point(50, 75))
        state.pointerDragged(to: point(120, 140), constrained: false)
        #expect(state.annotations.first != original)
        state.escape()
        #expect(state.annotations.first == original)
        #expect(state.selection == original.id)
        state.pointerUp(at: point(120, 140), constrained: false)
        #expect(state.annotations.first == original)
        // Only the creation is in the history.
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("Esc with no drag in progress takes the selection off")
    func escapeSelection() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        #expect(state.selection != nil)
        state.escape()
        #expect(state.selection == nil)
        #expect(state.annotations.count == 1)
    }

    // MARK: History

    @Test("undo and redo go back and forth, and a new change ends what could be redone")
    func undoRedo() {
        let state = state()
        for offset in [0, 30, 60] as [CGFloat] {
            drag(state, from: point(20, 20 + offset), to: point(120, 40 + offset))
        }
        #expect(state.annotations.count == 3)

        state.undo()
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.canUndo && state.canRedo)
        state.redo()
        #expect(state.annotations.count == 2)

        drag(state, from: point(200, 200), to: point(300, 250))
        #expect(state.annotations.count == 3)
        #expect(!state.canRedo)
        state.redo()
        #expect(state.annotations.count == 3)

        state.undo()
        state.undo()
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
        state.undo()  // nothing more to undo
        #expect(state.annotations.isEmpty)
    }

    @Test("undoing the drawing of the selected annotation takes the selection with it")
    func undoDropsTheSelection() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        #expect(state.selection != nil)
        state.undo()
        #expect(state.selection == nil)
    }

    @Test("redo brings back a step that can be undone again")
    func redoCanBeUndone() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.undo()
        #expect(!state.canUndo && state.canRedo)

        state.redo()
        #expect(state.annotations.count == 1)
        #expect(state.canUndo && !state.canRedo)

        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("redo does nothing while the mouse is down")
    func redoDuringADrag() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.undo()
        #expect(state.canRedo)

        state.pointerDown(at: point(200, 200))
        state.pointerDragged(to: point(300, 250), constrained: false)
        state.redo()
        #expect(state.annotations.isEmpty)
        state.pointerUp(at: point(300, 250), constrained: false)
        #expect(state.annotations.count == 1)
    }

    @Test("undo does nothing while the mouse is down")
    func undoDuringADrag() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.pointerDown(at: point(200, 200))
        state.pointerDragged(to: point(300, 250), constrained: false)
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.draft != nil)
        state.pointerUp(at: point(300, 250), constrained: false)
        #expect(state.annotations.count == 2)
    }

    @Test("a release without a press does nothing, and leaves no step in the history")
    func releaseWithoutAPress() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))

        state.pointerUp(at: point(300, 200), constrained: false)
        #expect(state.annotations.count == 1)

        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("a second press while the mouse is down does not begin another drag")
    func pressDuringADrag() throws {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.pointerDown(at: point(200, 200))
        state.pointerDragged(to: point(250, 250), constrained: false)
        state.pointerUp(at: point(250, 250), constrained: false)

        // The drawing that began first is the one that went on.
        let arrow = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(arrow.start == point(50, 50))
        #expect(arrow.end == point(250, 250))
    }

    // MARK: Delete

    @Test("delete does nothing while the mouse is down")
    func deleteDuringADrag() {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerDragged(to: point(120, 70), constrained: false)
        #expect(state.selection != nil)

        state.deleteSelection()
        #expect(state.annotations.count == 1)
        state.pointerUp(at: point(120, 70), constrained: false)
        #expect(state.annotations.count == 1)
        #expect(state.annotations.first?.start == point(70, 70))
    }

    @Test("delete removes the selected annotation, and undo brings it back")
    func deleting() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        let arrow = try #require(state.annotations.first)

        state.deleteSelection()
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        state.undo()
        #expect(state.annotations == [arrow])
        state.redo()
        #expect(state.annotations.isEmpty)
    }

    @Test("delete with nothing selected does nothing, and leaves no step in the history")
    func deletingNothing() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.escape()
        state.deleteSelection()
        #expect(state.annotations.count == 1)
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    // MARK: Copy and paste of annotations

    /// How far the first paste is from the annotation it copies, in x and in y.
    private let step = EditorState.pasteOffset

    @Test("copying changes nothing on the canvas, and is not a step of the history")
    func copyingChangesNothing() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        let before = state.annotations

        state.copySelection()

        #expect(state.canPaste)
        #expect(state.annotations == before)
        #expect(state.selection == before.first?.id)
        // The one step there is, is the drawing.
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("with nothing selected there is nothing to copy, and then nothing to paste")
    func copyingNothing() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.escape()

        state.copySelection()
        state.paste()

        #expect(!state.canPaste)
        #expect(state.annotations.count == 1)
    }

    @Test("a copy from before is kept when a later copy finds nothing selected")
    func copyingNothingKeepsTheEarlierCopy() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.escape()

        state.copySelection()

        #expect(state.canPaste)
        state.paste()
        #expect(state.annotations.count == 2)
    }

    @Test("paste adds a copy a step down and to the right, selected, and undo takes it away")
    func pasting() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        let original = try #require(state.annotations.first)
        state.copySelection()

        state.paste()

        #expect(state.annotations.count == 2)
        let pasted = try #require(state.annotations.last)
        #expect(pasted.id != original.id)
        #expect(pasted.kind == original.kind)
        #expect(pasted.style == original.style)
        #expect(pasted.start == point(50 + step, 50 + step))
        #expect(pasted.end == point(150 + step, 100 + step))
        // The original has not moved; the copy is what is selected.
        #expect(state.annotations.first == original)
        #expect(state.selection == pasted.id)
        #expect(state.hasAnnotations)

        state.undo()
        #expect(state.annotations == [original])
        #expect(state.selection == nil)
        state.redo()
        #expect(state.annotations.last == pasted)
    }

    @Test("a paste switches to the select tool, as what comes next is moving the copy")
    func pasteSwitchesToTheSelectTool() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        #expect(state.tool == .arrow)

        state.paste()

        let pasted = try #require(state.annotations.last)
        #expect(state.tool == .select)
        // The copy is still what is selected, and the attribute bar shows its look.
        #expect(state.selection == pasted.id)
        #expect(state.attributes == .controls(kind: .arrow, style: pasted.style))

        // Another paste finds the select tool on, and leaves it on.
        state.paste()
        #expect(state.tool == .select)
        #expect(state.annotations.count == 3)
    }

    @Test("after a paste a drag on the copy moves it, and does not draw another annotation")
    func pasteThenMove() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.paste()
        let pasted = try #require(state.annotations.last)

        // From a quarter along the copy, 30 points to the right and 20 down. Not its middle:
        // that is the bend handle now (M11.11), which would bend it instead of moving it.
        let quarter = point(75 + step, 62.5 + step)
        drag(state, from: quarter, to: point(quarter.x + 30, quarter.y + 20))

        #expect(state.annotations.count == 2)
        let moved = try #require(state.annotations.last)
        #expect(moved.id == pasted.id)
        #expect(moved.start == point(pasted.start.x + 30, pasted.start.y + 20))
        #expect(moved.end == point(pasted.end.x + 30, pasted.end.y + 20))
        #expect(state.selection == moved.id)
    }

    @Test("the tool stays where it was when a paste does nothing")
    func pasteThatDoesNothingKeepsTheTool() {
        let state = state()
        state.selectTool(.rectangle)

        // Nothing was copied.
        state.paste()

        #expect(state.tool == .rectangle)
        #expect(state.annotations.isEmpty)
    }

    @Test("undoing a paste does not bring the old tool back: the tool is not a step of the history")
    func undoingAPasteKeepsTheTool() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        #expect(state.tool == .arrow)
        state.paste()

        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.tool == .select)

        state.redo()
        #expect(state.annotations.count == 2)
        #expect(state.tool == .select)
    }

    @Test("each paste is a step further from the annotation that was copied")
    func pastesCascade() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()

        state.paste()
        state.paste()

        try #require(state.annotations.count == 3)
        #expect(Set(state.annotations.map(\.id)).count == 3)
        #expect(state.annotations[1].start == point(50 + step, 50 + step))
        #expect(state.annotations[2].start == point(50 + 2 * step, 50 + 2 * step))
        // Two pastes are two steps.
        state.undo()
        #expect(state.annotations.count == 2)
        state.undo()
        #expect(state.annotations.count == 1)
    }

    @Test("a paste stays inside the image, by giving up part of the step")
    func pasteStaysInside() throws {
        let state = state()
        state.selectTool(.rectangle)
        // 10 points from the bottom right corner of the 400 × 300 image.
        drag(state, from: point(300, 200), to: point(390, 290))
        state.copySelection()

        state.paste()

        let pasted = try #require(state.annotations.last)
        #expect(pasted.start == point(310, 210))
        #expect(pasted.end == point(400, 300))
    }

    @Test("what is pasted is the annotation as it was copied, not as it is now")
    func copyIsASnapshot() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.setColor(.blue)
        #expect(state.annotations.first?.style.color == .blue)

        state.paste()

        let pasted = try #require(state.annotations.last)
        #expect(pasted.style.color == .red)
    }

    @Test("an annotation that was deleted can still be pasted")
    func pasteAfterDeleting() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.deleteSelection()
        #expect(state.annotations.isEmpty)

        state.paste()

        #expect(state.annotations.count == 1)
        #expect(state.annotations.first?.start == point(50 + step, 50 + step))
    }

    @Test("copying another annotation starts the steps over")
    func copyingAgainStartsOver() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.paste()
        state.paste()
        // The paste left the select tool on; with the arrow tool this draws another one, which
        // is selected.
        state.selectTool(.arrow)
        drag(state, from: point(200, 200), to: point(300, 250))
        state.copySelection()

        state.paste()

        let pasted = try #require(state.annotations.last)
        #expect(pasted.start == point(200 + step, 200 + step))
    }

    @Test("copy and paste do nothing while an export is under way")
    func copyAndPasteWhileBusy() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))

        state.beginExport()
        state.copySelection()
        state.endExport()
        #expect(!state.canPaste)

        state.copySelection()
        state.beginExport()
        state.paste()
        #expect(state.annotations.count == 1)
        state.endExport()
        state.paste()
        #expect(state.annotations.count == 2)
    }

    @Test("copy and paste do nothing while the mouse is down")
    func copyAndPasteDuringADrag() {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerDragged(to: point(120, 70), constrained: false)

        state.paste()
        #expect(state.annotations.count == 1)
        state.pointerUp(at: point(120, 70), constrained: false)
        #expect(state.annotations.count == 1)
    }

    @Test("a paste that is refused leaves the tool as it is")
    func refusedPasteKeepsTheTool() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.copySelection()

        // With the mouse down, drawing another arrow.
        state.pointerDown(at: point(200, 200))
        state.pointerDragged(to: point(260, 240), constrained: false)
        state.paste()
        #expect(state.tool == .arrow)
        state.pointerUp(at: point(260, 240), constrained: false)

        // While an export is under way.
        state.beginExport()
        state.paste()
        #expect(state.tool == .arrow)
        state.endExport()
        #expect(state.annotations.count == 2)
    }

    // MARK: Attributes

    @Test("a change of look hits the selected annotation, can be undone, and is the new default")
    func styleOfTheSelection() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.setColor(.blue)
        #expect(state.annotations.first?.style.color == .blue)
        state.undo()
        #expect(state.annotations.first?.style.color == .red)

        // Whatever happened to that one, the next arrow is blue.
        state.escape()
        drag(state, from: point(50, 150), to: point(150, 200))
        #expect(state.annotations.last?.style.color == .blue)
    }

    @Test("only what changed becomes the default, not the whole look of the selected annotation")
    func onlyTheChangedPropertyIsTheDefault() throws {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))  // red, medium
        state.escape()
        state.setWidth(.thick)  // nothing selected: the arrow tool gets it
        #expect(state.annotations.first?.style.width == .medium)

        state.selectTool(.select)
        click(state, at: point(100, 75))
        state.setColor(.blue)  // the annotation: blue and medium
        let arrow = try #require(state.annotations.first)
        #expect(arrow.style == AnnotationStyle(color: .blue, width: .medium, isFilled: false))

        state.selectTool(.arrow)
        drag(state, from: point(50, 150), to: point(150, 200))
        // The next arrow: the new color, and the width that was set before.
        #expect(
            state.annotations.last?.style
                == AnnotationStyle(color: .blue, width: .thick, isFilled: false))
    }

    @Test("every kind has its own defaults")
    func defaultsPerKind() {
        let state = state()
        state.setColor(.green)
        state.selectTool(.rectangle)
        #expect(state.attributes == .controls(kind: .rectangle, style: AnnotationStyle()))
        state.setWidth(.thin)
        state.selectTool(.arrow)
        #expect(
            state.attributes
                == .controls(
                    kind: .arrow, style: AnnotationStyle(color: .green, width: .medium)))
    }

    @Test("fill is for a rectangle and an ellipse, not for an arrow")
    func fill() {
        let state = state()
        state.setFilled(true)  // the arrow tool
        #expect(state.attributes == .controls(kind: .arrow, style: AnnotationStyle()))

        drag(state, from: point(50, 50), to: point(150, 100))
        state.setFilled(true)  // the arrow that is selected
        #expect(state.annotations.first?.style.isFilled == false)
        // The change did not make a step in the history either.
        state.undo()
        #expect(state.annotations.isEmpty)

        state.selectTool(.ellipse)
        state.setFilled(true)
        #expect(
            state.attributes
                == .controls(kind: .ellipse, style: AnnotationStyle(isFilled: true)))
        drag(state, from: point(50, 50), to: point(150, 100))
        #expect(state.annotations.first?.style.isFilled == true)
    }

    @Test("the attribute bar shows nothing with the selection tool and nothing selected")
    func attributeBar() {
        let state = state()
        state.selectTool(.select)
        #expect(state.attributes == .nothing)

        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.selectTool(.select)
        click(state, at: point(50, 75))
        #expect(state.attributes == .controls(kind: .rectangle, style: AnnotationStyle()))
        state.escape()
        #expect(state.attributes == .nothing)
    }

    @Test("a look that is the one the annotation has is not a step of the history")
    func sameStyleIsNoStep() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))

        state.setColor(.red)
        state.setWidth(.medium)
        state.undo()
        // The one step that is undone is the drawing.
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("the look of the annotation that is being moved cannot be changed in the middle of it")
    func styleDuringADrag() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerDragged(to: point(120, 70), constrained: false)

        state.setColor(.blue)
        #expect(state.annotations.first?.style.color == .red)

        state.pointerUp(at: point(120, 70), constrained: false)
        #expect(state.annotations.first?.style.color == .red)
        // The move, and the drawing: nothing else is in the history.
        state.undo()
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("with an annotation selected the bar shows it, even when the tool has another look")
    func attributesOfTheSelection() {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        state.setColor(.blue)
        #expect(
            state.attributes == .controls(kind: .rectangle, style: AnnotationStyle(color: .blue)))

        // Undo makes the rectangle red again, and it is still selected; the tool stays blue.
        state.undo()
        #expect(state.selection != nil)
        #expect(state.attributes == .controls(kind: .rectangle, style: AnnotationStyle()))
    }

    @Test("a change of look with nothing selected and the selection tool does nothing")
    func styleWithoutATarget() {
        let state = state()
        state.selectTool(.select)
        state.setColor(.blue)
        state.setWidth(.thick)
        state.selectTool(.arrow)
        #expect(state.attributes == .controls(kind: .arrow, style: AnnotationStyle()))
    }

    // MARK: Tools

    @Test("another tool takes the selection off, the same tool does not")
    func switchingTools() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        #expect(state.selection != nil)
        state.selectTool(.arrow)
        #expect(state.selection != nil)
        state.selectTool(.rectangle)
        #expect(state.selection == nil)
        #expect(state.tool == .rectangle)
    }

    @Test("another tool cannot be chosen while the mouse is down; the drawing ends as it began")
    func switchingToolsDuringADrag() {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.selectTool(.rectangle)
        #expect(state.tool == .arrow)
        #expect(state.draft?.kind == .arrow)

        state.pointerUp(at: point(150, 100), constrained: false)
        #expect(state.annotations.map(\.kind) == [.arrow])
        #expect(state.tool == .arrow)
    }

    // MARK: Zoom

    @Test("the fit zoom follows the viewport, a scale the user chose does not")
    func zoom() {
        let state = EditorState(
            imageSize: CGSize(width: 1512, height: 982), viewport: CGSize(width: 1323, height: 722))
        #expect(
            state.zoom
                == .fit(imageSize: state.imageSize, viewport: CGSize(width: 1323, height: 722)))
        #expect(state.zoom.scale == 0.7009)

        state.viewportChanged(to: CGSize(width: 1500, height: 850))
        #expect(state.zoom.mode == .fit)
        #expect(state.zoom.scale == 0.8252)

        state.zoomIn()
        #expect(state.zoom.mode == .fixed)
        let chosen = state.zoom.scale
        state.viewportChanged(to: CGSize(width: 900, height: 500))
        #expect(state.zoom.scale == chosen)

        state.toggleFit()
        #expect(state.zoom.mode == .fit)
        #expect(
            state.zoom.scale
                == EditorGeometry.fitScale(
                    imageSize: state.imageSize, viewport: CGSize(width: 900, height: 500)))
        state.toggleFit()
        #expect(state.zoom == .actualSize)

        state.zoomOut()
        #expect(state.zoom.scale == 0.8)
        state.fitToWindow()
        #expect(state.zoom.mode == .fit)
        state.actualSize()
        #expect(state.zoom == .actualSize)
        state.userZoomed(to: 3)
        #expect(state.zoom == .fixed(3))
    }

    @Test("a long picture, such as a scroll capture, opens at the fit of its width, not at 31%")
    func longPictureOpens() {
        // 1660 × 4926 pixels of a Retina display, in a canvas that is 878 × 778.
        let long = CGSize(width: 830, height: 2463)
        let canvas = CGSize(width: 878, height: 778)
        let state = EditorState(imageSize: long, viewport: canvas)
        #expect(state.zoom == .fixed(1))

        // The whole of it is one command away, and so is the way back.
        state.fitToWindow()
        #expect(state.zoom.mode == .fit)
        #expect(state.zoom.scale == 0.3098)
        state.toggleFit()
        #expect(state.zoom == .actualSize)
    }

    @Test(
        "the scale a long picture opened with is a scale the user chose: the window does not move it"
    )
    func longPictureStaysPut() {
        let state = EditorState(
            imageSize: CGSize(width: 830, height: 2463), viewport: CGSize(width: 878, height: 778))
        state.viewportChanged(to: CGSize(width: 1200, height: 500))
        #expect(state.zoom == .fixed(1))
    }

    @Test("a window with a scroller that has a column of its own opens a long picture to fit it")
    func longPictureWithAScroller() {
        let state = EditorState(
            imageSize: CGSize(width: 830, height: 2463), viewport: CGSize(width: 878, height: 778),
            scrollerWidth: 15)
        #expect(state.zoom == .fixed(0.9829))
    }

    @Test("a picture that is legible whole opens whole, long or not, and a window follows it")
    func legiblePictureOpensWhole() {
        // 2560 × 1440: 0.5072 in the canvas of the biggest window.
        let state = EditorState(
            imageSize: CGSize(width: 2560, height: 1440), viewport: CGSize(width: 1323, height: 778)
        )
        #expect(state.zoom.mode == .fit)
        #expect(state.zoom.scale == 0.5072)
    }

    // MARK: Export

    @Test("while an export is under way nothing can be changed")
    func busy() {
        let state = state()
        drag(state, from: point(50, 50), to: point(150, 100))
        state.beginExport()
        #expect(state.isBusy)

        drag(state, from: point(200, 200), to: point(300, 250))
        state.selectTool(.rectangle)
        state.setColor(.blue)
        state.deleteSelection()
        state.undo()
        state.escape()
        #expect(state.annotations.count == 1)
        #expect(state.tool == .arrow)
        #expect(state.selection != nil)
        #expect(state.annotations.first?.style.color == .red)

        state.endExport()
        state.undo()
        #expect(state.annotations.isEmpty)

        // Redo is a change as well.
        state.beginExport()
        state.redo()
        #expect(state.annotations.isEmpty)
        state.endExport()
        state.redo()
        #expect(state.annotations.count == 1)
    }

    @Test("an export that begins in the middle of a drag puts the drag back")
    func exportDuringADrag() throws {
        let state = state()
        state.selectTool(.rectangle)
        drag(state, from: point(50, 50), to: point(150, 100))
        let original = try #require(state.annotations.first)
        state.selectTool(.select)

        state.pointerDown(at: point(50, 75))
        state.pointerDragged(to: point(120, 140), constrained: false)
        state.beginExport()
        #expect(state.annotations == [original])
        state.endExport()
        // The mouse going up afterwards changes nothing.
        state.pointerUp(at: point(120, 140), constrained: false)
        #expect(state.annotations == [original])
    }
}
