import CoreGraphics
import Testing

@testable import SnapFlare

/// The pen and the mosaic in the editor state (F-005, M3.2a): what a drag makes, how the stroke
/// is selected and moved, and what the attribute bar has to say about each. Both draw strokes,
/// and are the same in all but their look, so most of what follows runs for both.
private let strokeTools: [EditorTool] = [.pen, .mosaic]

@MainActor
@Suite("EditorStateStrokes")
struct EditorStateStrokeTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state(tool: EditorTool = .pen) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        state.selectTool(tool)
        return state
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// Down and then up and down again, 20 or more points apart each time.
    private var zigzag: [CGPoint] {
        [point(50, 50), point(100, 100), point(150, 60), point(200, 110)]
    }

    /// Presses at the first point, drags through the ones in between and lets go at the last.
    private func stroke(_ state: EditorState, through points: [CGPoint], constrained: Bool = false)
    {
        guard let first = points.first, let last = points.last else { return }
        state.pointerDown(at: first)
        for next in points.dropFirst().dropLast() {
            state.pointerDragged(to: next, constrained: constrained)
        }
        state.pointerUp(at: last, constrained: constrained)
    }

    private func click(_ state: EditorState, at location: CGPoint) {
        state.pointerDown(at: location)
        state.pointerUp(at: location, constrained: false)
    }

    /// Takes hold of a stroke the way a user does: with the selection tool, by clicking on its
    /// line. A stroke is not selected when it is drawn. The default point is on the first part
    /// of `zigzag`.
    private func select(_ state: EditorState, at location: CGPoint = CGPoint(x: 75, y: 75)) {
        state.selectTool(.select)
        click(state, at: location)
    }

    // MARK: The tools

    @Test(
        "the tools are in the order of the bar, and the pen, the highlighter and the mosaic draw strokes"
    )
    func tools() {
        #expect(
            EditorTool.allCases == [
                .select, .arrow, .line, .rectangle, .ellipse, .pen, .highlight, .spotlight,
                .text, .step, .mosaic, .watermark, .crop,
            ])
        #expect(EditorTool.pen.kind == .pen)
        #expect(EditorTool.mosaic.kind == .mosaic)
        #expect(EditorTool.highlight.kind == .highlight)
        #expect(
            EditorTool.allCases.compactMap(\.kind).filter(\.isStroke)
                == [.pen, .highlight, .mosaic])
    }

    // MARK: Drawing

    @Test(
        "a drag makes a stroke through the points of the drag, leaves nothing selected, and the tool stays",
        arguments: strokeTools)
    func drawing(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(state, through: zigzag)

        let made = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(made.kind == tool.kind)
        #expect(made.points == zigzag)
        #expect(made.start == zigzag.first && made.end == zigzag.last)
        #expect(state.selection == nil)
        #expect(state.draft == nil)
        #expect(state.tool == tool)
        #expect(state.canUndo)
    }

    @Test("what a drag draws stays selected, except a stroke: a scribble is not picked out")
    func selectedAfterDrawing() {
        for tool in [EditorTool.arrow, .rectangle, .ellipse] {
            let state = state(tool: tool)
            stroke(state, through: [point(50, 50), point(150, 120)])
            #expect(state.annotations.count == 1, "\(tool)")
            #expect(state.selection == state.annotations.first?.id, "\(tool)")
        }
        for tool in strokeTools {
            let state = state(tool: tool)
            stroke(state, through: [point(50, 50), point(150, 120)])
            #expect(state.annotations.count == 1, "\(tool)")
            #expect(state.selection == nil, "\(tool)")
        }
    }

    @Test("stroke after stroke, nothing is ever selected on the way", arguments: strokeTools)
    func strokeAfterStroke(tool: EditorTool) {
        let state = state(tool: tool)
        for index in 0..<3 {
            let y = 40 + 60 * CGFloat(index)
            state.pointerDown(at: point(50, y))
            state.pointerDragged(to: point(120, y + 20), constrained: false)
            #expect(state.selection == nil)
            state.pointerUp(at: point(200, y), constrained: false)
            #expect(state.selection == nil)
        }
        #expect(state.annotations.count == 3)
    }

    @Test(
        "the stroke shows while the mouse is down, once it is 3 points from where it began",
        arguments: strokeTools)
    func draft(tool: EditorTool) throws {
        let state = state(tool: tool)
        state.pointerDown(at: point(100, 100))
        #expect(state.draft == nil)
        state.pointerDragged(to: point(102, 100), constrained: false)
        #expect(state.draft == nil)

        state.pointerDragged(to: point(110, 100), constrained: false)
        let draft = try #require(state.draft)
        #expect(draft.kind == tool.kind)
        #expect(draft.points == [point(100, 100), point(102, 100), point(110, 100)])
        #expect(state.annotations.isEmpty)

        // It grows with the drag, and having been a stroke it stays one, back where it began.
        state.pointerDragged(to: point(100, 100), constrained: false)
        #expect(state.draft?.points.count == 4)
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(state.draft == nil)
        #expect(state.annotations.count == 1)
    }

    @Test(
        "a click, or a stroke that stays within 3 points of its start, makes nothing",
        arguments: strokeTools)
    func tooShort(tool: EditorTool) {
        let state = state(tool: tool)
        stroke(state, through: zigzag)

        click(state, at: point(300, 250))
        #expect(state.annotations.count == 1)
        #expect(state.selection == nil)

        stroke(
            state, through: [point(300, 250), point(301, 251), point(302, 250), point(300, 252)])
        #expect(state.annotations.count == 1)
        #expect(state.draft == nil)

        // Neither was a step of the history: one undo takes the first stroke back.
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("a point less than 1 from the one kept before is left out", arguments: strokeTools)
    func sampling(tool: EditorTool) throws {
        let state = state(tool: tool)
        state.pointerDown(at: point(100, 100))
        // A slow drag, a quarter of a point at a time.
        for step in 1...40 {
            state.pointerDragged(to: point(100 + CGFloat(step) / 4, 100), constrained: false)
        }
        state.pointerUp(at: point(110, 100), constrained: false)

        let made = try #require(state.annotations.first)
        #expect(made.points == (100...110).map { point(CGFloat($0), 100) })
    }

    @Test("where the mouse is let go the stroke ends, however near, but not twice in one place")
    func lastPoint() throws {
        let state = state()
        stroke(state, through: [point(100, 100), point(110, 100), point(110.4, 100)])
        stroke(state, through: [point(100, 150), point(110, 150), point(110, 150)])

        // A wrong number of strokes has to fail the test here, not crash it at an index below.
        try #require(state.annotations.count == 2)
        #expect(
            state.annotations[0].points == [point(100, 100), point(110, 100), point(110.4, 100)])
        #expect(state.annotations[0].end == point(110.4, 100))
        #expect(state.annotations[1].points == [point(100, 150), point(110, 150)])
    }

    @Test("a stroke goes no further than the edge of the image", arguments: strokeTools)
    func insideTheImage(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(
            state,
            through: [point(100, 100), point(450, 150), point(200, 400), point(-50, 100)])

        let made = try #require(state.annotations.first)
        #expect(made.points == [point(100, 100), point(400, 150), point(200, 300), point(0, 100)])
    }

    @Test("⇧ does nothing to a stroke", arguments: strokeTools)
    func constrained(tool: EditorTool) throws {
        let free = state(tool: tool)
        stroke(free, through: zigzag)
        let held = state(tool: tool)
        stroke(held, through: zigzag, constrained: true)

        #expect(try #require(held.annotations.first).points == zigzag)
        #expect(held.annotations.first?.points == free.annotations.first?.points)
    }

    @Test("Esc during a stroke drops it, and the mouse going up afterwards does nothing")
    func escapeStroking() {
        let state = state(tool: .mosaic)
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

    @Test("an export that begins in the middle of a stroke puts the stroke back")
    func exportDuringAStroke() {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.beginExport()
        #expect(state.draft == nil)
        #expect(state.annotations.isEmpty)
        state.endExport()
    }

    // MARK: Selecting and moving

    @Test(
        "a stroke has no handles: a drag from the corner of its box does not resize it",
        arguments: strokeTools)
    func noHandles(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(state, through: [point(100, 100), point(200, 100), point(200, 200)])
        let first = try #require(state.annotations.first)
        select(state, at: point(150, 100))
        #expect(state.selection == first.id)

        // The box is (100, 100) to (200, 200), and its corner (100, 200) is far from the line. A
        // rectangle selected would be resized from there; a stroke has nothing to take hold of,
        // so the press lands on nothing, which lets go of the selection.
        state.pointerDown(at: point(100, 200))
        state.pointerDragged(to: point(60, 260), constrained: false)
        state.pointerUp(at: point(60, 260), constrained: false)
        #expect(state.annotations == [first])
        #expect(state.selection == nil)
    }

    @Test("with the selection tool a click selects a stroke where its line is, not its box")
    func selectingAlongTheLine() throws {
        for tool in strokeTools {
            let state = state(tool: tool)
            stroke(state, through: [point(100, 100), point(200, 100), point(200, 200)])
            let made = try #require(state.annotations.first)
            state.selectTool(.select)

            // Inside the box, 90 points from the line.
            click(state, at: point(100, 190))
            #expect(state.selection == nil, "\(tool)")
            // On the first part, and on the second.
            click(state, at: point(150, 100))
            #expect(state.selection == made.id, "\(tool)")
            click(state, at: point(300, 300))
            #expect(state.selection == nil, "\(tool)")
            click(state, at: point(200, 150))
            #expect(state.selection == made.id, "\(tool)")
        }
    }

    @Test("a stroke is reached from half its width and 6 points of the screen")
    func reach() {
        // The pen is 4 points wide: 2 to a side, and 6 more, so 8 away is in and 10 is out. The
        // brush of a mosaic is 28 wide: 14 and 6, so 20 is in and 22 is out.
        for (tool, near, far) in [(EditorTool.pen, 8.0, 10.0), (.mosaic, 20.0, 22.0)] {
            let state = state(tool: tool)
            stroke(state, through: [point(100, 100), point(200, 100)])
            state.selectTool(.select)

            click(state, at: point(150, 100 + near))
            #expect(state.selection != nil, "\(tool) \(near)")
            click(state, at: point(150, 100 + far))
            #expect(state.selection == nil, "\(tool) \(far)")
        }
    }

    @Test("of strokes on top of each other the one drawn last is selected")
    func topOneFirst() throws {
        let state = state()
        stroke(state, through: [point(100, 100), point(200, 100)])
        stroke(state, through: [point(150, 50), point(150, 150)])
        let top = try #require(state.annotations.last)
        state.selectTool(.select)

        click(state, at: point(150, 100))
        #expect(state.selection == top.id)
    }

    @Test(
        "with the selection tool a drag moves the whole stroke, in one step", arguments: strokeTools
    )
    func moving(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(state, through: zigzag)
        state.selectTool(.select)

        state.pointerDown(at: point(75, 75))
        state.pointerDragged(to: point(90, 85), constrained: false)
        state.pointerUp(at: point(105, 95), constrained: false)

        let moved = try #require(state.annotations.first)
        #expect(moved.points == zigzag.map { point($0.x + 30, $0.y + 20) })
        #expect(moved.start == moved.points.first && moved.end == moved.points.last)
        #expect(state.selection == moved.id)

        state.undo()
        #expect(state.annotations.first?.points == zigzag)
        // The undo before it is the drawing of the stroke.
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test(
        "a stroke is moved no further than the edge of the image, all of it", arguments: strokeTools
    )
    func movingStopsAtTheEdge(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(state, through: zigzag)
        state.selectTool(.select)

        state.pointerDown(at: point(75, 75))
        state.pointerUp(at: point(1075, 1075), constrained: false)

        // The right most point is at 200 and the lowest at 110: 200 and 190 to go.
        let moved = try #require(state.annotations.first)
        #expect(moved.points == zigzag.map { point($0.x + 200, $0.y + 190) })
    }

    @Test("Esc during a move puts the stroke back and leaves it selected")
    func escapeMoving() throws {
        let state = state()
        stroke(state, through: zigzag)
        state.selectTool(.select)
        state.pointerDown(at: point(75, 75))
        state.pointerDragged(to: point(175, 175), constrained: false)
        #expect(state.annotations.first?.points != zigzag)

        state.escape()
        #expect(state.annotations.first?.points == zigzag)
        #expect(state.selection == state.annotations.first?.id)
    }

    // MARK: History, delete, copy and paste

    @Test(
        "a stroke is one step of the history, and comes back whole with redo",
        arguments: strokeTools)
    func history(tool: EditorTool) {
        let state = state(tool: tool)
        stroke(state, through: zigzag)
        let drawn = state.annotations

        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        state.redo()
        #expect(state.annotations == drawn)
        #expect(!state.canRedo)
    }

    @Test("delete removes the selected stroke, and undo brings it back with all its points")
    func deleting() {
        let state = state(tool: .mosaic)
        stroke(state, through: zigzag)
        let drawn = state.annotations
        select(state)

        state.deleteSelection()
        #expect(state.annotations.isEmpty)
        state.undo()
        #expect(state.annotations == drawn)
    }

    @Test(
        "a paste is a copy of the whole stroke, a step down and to the right",
        arguments: strokeTools)
    func pasting(tool: EditorTool) throws {
        let state = state(tool: tool)
        stroke(state, through: zigzag)
        let original = try #require(state.annotations.first)
        select(state)

        state.copySelection()
        state.paste()

        #expect(state.annotations.count == 2)
        let pasted = try #require(state.annotations.last)
        #expect(pasted.points == zigzag.map { point($0.x + 20, $0.y + 20) })
        #expect(pasted.start == pasted.points.first && pasted.end == pasted.points.last)
        #expect(pasted.kind == original.kind)
        #expect(pasted.style == original.style)
        #expect(pasted.id != original.id)
        #expect(state.annotations.first == original)
        #expect(state.selection == pasted.id)
        #expect(state.tool == .select)

        state.undo()
        #expect(state.annotations == [original])
    }

    @Test("a pasted stroke stays inside the image, by giving up part of the step")
    func pasteStaysInside() throws {
        let state = state()
        stroke(state, through: [point(300, 200), point(390, 290)])
        select(state, at: point(345, 245))
        state.copySelection()
        state.paste()

        // 10 points of room to the right and below, not 20.
        let pasted = try #require(state.annotations.last)
        #expect(pasted.points == [point(310, 210), point(400, 300)])
    }

    // MARK: Attributes

    @Test("the attribute bar shows the kind of the tool, with the look it has next")
    func attributesOfTheTools() {
        for tool in strokeTools {
            let state = state(tool: tool)
            #expect(state.attributes == .controls(kind: tool.kind!, style: AnnotationStyle()))
        }
        let defaults = AnnotationStyle()
        #expect(defaults.effect == .pixelate && defaults.strength == .medium)
    }

    @Test("the effect and the strength go to the selected mosaic, one step each, and can be undone")
    func effectAndStrengthOfTheSelection() throws {
        let state = state(tool: .mosaic)
        stroke(state, through: zigzag)
        select(state)

        state.setEffect(.blur)
        state.setStrength(.strong)
        let style = try #require(state.selectedAnnotation?.style)
        #expect(style.effect == .blur && style.strength == .strong)
        #expect(state.attributes == .controls(kind: .mosaic, style: style))

        state.undo()
        #expect(state.selectedAnnotation?.style.strength == .medium)
        #expect(state.selectedAnnotation?.style.effect == .blur)
        state.undo()
        #expect(state.selectedAnnotation?.style.effect == .pixelate)
        // The stroke was drawn as before.
        #expect(state.selectedAnnotation?.points == zigzag)
    }

    @Test("the effect and the strength are what the next mosaic starts with, and the pen's own")
    func effectAndStrengthAreTheDefault() throws {
        let state = state(tool: .mosaic)
        state.setEffect(.blur)
        state.setStrength(.weak)
        stroke(state, through: zigzag)

        let first = try #require(state.annotations.first)
        #expect(first.style.effect == .blur && first.style.strength == .weak)
        // And no step of the history for it: the stroke is the only one.
        state.undo()
        #expect(!state.canUndo)

        // The pen has no effect to set, and the mosaic keeps its own.
        state.selectTool(.pen)
        #expect(state.attributes == .controls(kind: .pen, style: AnnotationStyle()))
        state.selectTool(.mosaic)
        guard case .controls(_, let style) = state.attributes else {
            Issue.record("A mosaic has controls")
            return
        }
        #expect(style.effect == .blur && style.strength == .weak)
    }

    @Test("the width of the pen and the brush of the mosaic are each their own")
    func widthsAreEachTheirOwn() {
        let state = state(tool: .pen)
        state.setWidth(.thick)
        state.selectTool(.mosaic)
        #expect(state.attributes == .controls(kind: .mosaic, style: AnnotationStyle()))
        state.setWidth(.thin)
        state.selectTool(.pen)
        var thick = AnnotationStyle()
        thick.width = .thick
        #expect(state.attributes == .controls(kind: .pen, style: thick))
    }

    @Test("what a kind has no use for does nothing, and is not a step of the history")
    func whatAKindHasNoUseFor() throws {
        let mosaic = state(tool: .mosaic)
        stroke(mosaic, through: zigzag)
        select(mosaic)
        let before = try #require(mosaic.selectedAnnotation)
        mosaic.setColor(.green)
        mosaic.setFilled(true)
        #expect(mosaic.selectedAnnotation == before)
        // The color is not kept for the next mosaic either.
        mosaic.selectTool(.mosaic)
        #expect(mosaic.attributes == .controls(kind: .mosaic, style: AnnotationStyle()))

        let pen = state(tool: .pen)
        stroke(pen, through: zigzag)
        select(pen)
        let drawn = try #require(pen.selectedAnnotation)
        pen.setFilled(true)
        pen.setEffect(.blur)
        pen.setStrength(.strong)
        #expect(pen.selectedAnnotation == drawn)

        // So the only step to undo is the stroke.
        mosaic.undo()
        pen.undo()
        #expect(mosaic.annotations.isEmpty && !mosaic.canUndo)
        #expect(pen.annotations.isEmpty && !pen.canUndo)
    }

    @Test("a mosaic that is being drawn cannot have its effect changed, nor can one that is busy")
    func effectDuringADragOrAnExport() throws {
        let state = state(tool: .mosaic)
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.setEffect(.blur)
        state.pointerUp(at: point(150, 100), constrained: false)
        #expect(state.annotations.first?.style.effect == .pixelate)

        // On the line of the stroke, which is from (50, 50) to (150, 100).
        select(state, at: point(100, 75))
        state.beginExport()
        state.setStrength(.strong)
        state.endExport()
        #expect(state.selectedAnnotation?.style.strength == .medium)
    }

    @Test("choosing another tool takes the selected stroke's selection off", arguments: strokeTools)
    func switchingTools(tool: EditorTool) {
        let state = state(tool: tool)
        stroke(state, through: zigzag)
        select(state)
        #expect(state.selection != nil)

        state.selectTool(tool)
        #expect(state.selection == nil)
    }
}
