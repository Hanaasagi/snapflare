import Combine
import CoreGraphics
import Testing

@testable import SnapFlare

/// The crop tool in the state of the editor (F-005, M10.2): a drag chooses what to keep, the
/// handles and the inside of the selection change it, ✓ cuts the picture to it and ✕ gives it up,
/// and either way the tool from before the crop is back. What is chosen is not a step of the
/// history. Undo and redo restore the committed choice while the tool stays open.
@MainActor
@Suite("EditorStateCropTool")
struct EditorStateCropToolTests {
    private let chosen = CGRect(x: 100, y: 80, width: 200, height: 120)

    private func makeState(pixelScale: CGFloat = 1) -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600),
            pixelScale: pixelScale)
    }

    /// A state with the crop tool on, and the selection `chosen` made.
    private func stateWithSelection() -> EditorState {
        let state = makeState()
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        return state
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    private func drag(_ state: EditorState, from start: CGPoint, to end: CGPoint) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: false)
        state.pointerUp(at: end, constrained: false)
    }

    // MARK: Entering

    @Test("the crop tool is the last of the tools, draws nothing, and starts with no selection")
    func entering() {
        let state = makeState()
        state.selectTool(.crop)
        #expect(state.tool == .crop)
        #expect(state.tool.kind == nil)
        #expect(state.cropSelection == nil)
        #expect(state.crop == nil)
        #expect(!state.canUndo)
    }

    @Test(
        "the crop has nothing to set, as the select tool has nothing, and the others are as they were"
    )
    func attributes() {
        let state = makeState()
        state.selectTool(.select)
        #expect(state.attributes == .nothing)
        state.selectTool(.crop)
        #expect(state.attributes == .nothing)
        state.selectTool(.arrow)
        #expect(state.attributes == .controls(kind: .arrow, style: AnnotationStyle()))
    }

    @Test("choosing the crop takes the selection of an annotation off")
    func enteringDeselects() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(80, 80))
        #expect(state.selection != nil)
        state.selectTool(.crop)
        #expect(state.selection == nil)
    }

    // MARK: Choosing

    @Test("a drag chooses a rectangle with the press for one corner, whichever way it goes")
    func choosing() {
        for (start, end) in [
            (point(100, 80), point(300, 200)), (point(300, 200), point(100, 80)),
            (point(300, 80), point(100, 200)), (point(100, 200), point(300, 80)),
        ] {
            let state = makeState()
            state.selectTool(.crop)
            drag(state, from: start, to: end)
            #expect(state.cropSelection == chosen, "from \(start) to \(end)")
            // What is chosen is not a step, and cuts nothing yet.
            #expect(state.crop == nil)
            #expect(!state.canUndo)
        }
    }

    @Test("the selection follows the mouse while the button is down")
    func followsTheMouse() {
        let state = makeState()
        state.selectTool(.crop)
        state.pointerDown(at: point(100, 80))
        #expect(state.cropSelection == nil)
        state.pointerDragged(to: point(150, 120), constrained: false)
        #expect(state.cropSelection == rect(100, 80, 50, 40))
        state.pointerDragged(to: point(300, 200), constrained: false)
        #expect(state.cropSelection == chosen)
        state.pointerUp(at: point(300, 200), constrained: false)
        #expect(state.cropSelection == chosen)
    }

    @Test("the selection is kept in the picture, and a press in the margin is at its edge")
    func insideThePicture() {
        let state = makeState()
        state.selectTool(.crop)
        drag(state, from: point(-20, -20), to: point(500, 500))
        #expect(state.cropSelection == rect(0, 0, 400, 300))

        let another = makeState()
        another.selectTool(.crop)
        drag(another, from: point(50, 50), to: point(500, 100))
        #expect(another.cropSelection == rect(50, 50, 350, 50))
    }

    @Test("no side is shorter than 8 points")
    func smallest() {
        let state = makeState()
        state.selectTool(.crop)
        drag(state, from: point(100, 100), to: point(104, 300))
        #expect(state.cropSelection == rect(100, 100, 8, 200))
    }

    @Test("a drag of less than three points is a click: no selection, and the one there stays")
    func click() {
        let state = makeState()
        state.selectTool(.crop)
        drag(state, from: point(100, 100), to: point(102, 101))
        #expect(state.cropSelection == nil)

        drag(state, from: point(100, 80), to: point(300, 200))
        drag(state, from: point(10, 10), to: point(11, 12))
        #expect(state.cropSelection == chosen)
    }

    @Test("a drag outside the selection makes a new one in its place")
    func replacing() {
        let state = stateWithSelection()
        drag(state, from: point(10, 10), to: point(60, 50))
        #expect(state.cropSelection == rect(10, 10, 50, 40))
    }

    // MARK: Changing the selection

    @Test("a drag inside the selection moves it, and it stops at the edge of the picture")
    func moving() {
        let state = stateWithSelection()
        drag(state, from: point(200, 140), to: point(230, 150))
        #expect(state.cropSelection == rect(130, 90, 200, 120))
        drag(state, from: point(230, 150), to: point(900, 900))
        #expect(state.cropSelection == rect(200, 180, 200, 120))
        drag(state, from: point(300, 240), to: point(-900, -900))
        #expect(state.cropSelection == rect(0, 0, 200, 120))
    }

    @Test("the previous choice can move and grow to the screenshot edges")
    func insideACutPicture() {
        let state = makeState()
        state.crop(to: chosen)
        state.selectTool(.crop)
        #expect(state.cropSelection == chosen)
        #expect(state.frame == rect(0, 0, 400, 300))
        #expect(state.picture == chosen)
        drag(state, from: point(200, 140), to: point(450, 350))
        #expect(state.cropSelection == rect(200, 180, 200, 120))
        drag(state, from: point(300, 240), to: point(-90, -90))
        #expect(state.cropSelection == rect(0, 0, 200, 120))
        drag(state, from: point(200, 120), to: point(450, 350))
        #expect(state.cropSelection == rect(0, 0, 400, 300))
        #expect(state.crop == chosen)
        state.applyCrop()
        #expect(state.crop == nil)
        state.undo()
        #expect(state.crop == chosen)
    }

    @Test("a click inside the selection changes nothing")
    func clickInside() {
        let state = stateWithSelection()
        drag(state, from: point(200, 140), to: point(200, 140))
        #expect(state.cropSelection == chosen)
    }

    @Test("a drag on a handle changes the side or the corner it is on, and not the others")
    func resizing() {
        let cases: [(from: CGPoint, to: CGPoint, result: CGRect)] = [
            // The middle of the right side: only the right side moves.
            (point(300, 140), point(350, 40), rect(100, 80, 250, 120)),
            // The middle of the top.
            (point(200, 80), point(250, 50), rect(100, 50, 200, 150)),
            // The bottom right corner, and the top left.
            (point(300, 200), point(350, 260), rect(100, 80, 250, 180)),
            (point(100, 80), point(60, 40), rect(60, 40, 240, 160)),
            // Past the other side: it turns over.
            (point(100, 140), point(350, 140), rect(300, 80, 50, 120)),
            // And no side is shorter than 8.
            (point(300, 140), point(103, 140), rect(100, 80, 8, 120)),
        ]
        for each in cases {
            let state = stateWithSelection()
            drag(state, from: each.from, to: each.to)
            #expect(state.cropSelection == each.result, "from \(each.from) to \(each.to)")
        }
    }

    @Test(
        "an edge takes hold 10 points of the screen outside the selection, which is fewer points of the image zoomed in"
    )
    func reachFollowsTheZoom() {
        // The right edge is at x = 300, and its band reaches 10 points out. A press in the band
        // keeps its distance from the edge, which is 9 points here, so the edge does not jump to
        // the mouse.
        let near = stateWithSelection()
        drag(near, from: point(309, 140), to: point(350, 140))
        #expect(near.cropSelection == rect(100, 80, 241, 120))
        let far = stateWithSelection()
        drag(far, from: point(311, 140), to: point(350, 180))
        #expect(far.cropSelection == rect(311, 140, 39, 40))

        // At 200% the band reaches 5 points of the image out.
        let zoomed = stateWithSelection()
        zoomed.userZoomed(to: 2)
        drag(zoomed, from: point(304, 140), to: point(350, 140))
        #expect(zoomed.cropSelection == rect(100, 80, 246, 120))
        let notZoomed = stateWithSelection()
        notZoomed.userZoomed(to: 2)
        drag(notZoomed, from: point(306, 140), to: point(350, 180))
        #expect(notZoomed.cropSelection == rect(306, 140, 44, 40))
    }

    @Test("Esc in the middle of a drag puts the selection back as it was, and nothing more")
    func escape() {
        let state = stateWithSelection()
        state.pointerDown(at: point(200, 140))
        state.pointerDragged(to: point(250, 160), constrained: false)
        #expect(state.cropSelection != chosen)
        state.escape()
        #expect(state.cropSelection == chosen)
        // The drag is over: the button going up does nothing.
        state.pointerUp(at: point(250, 160), constrained: false)
        #expect(state.cropSelection == chosen)

        // A new selection that was not made yet is not made.
        state.pointerDown(at: point(10, 10))
        state.pointerDragged(to: point(60, 60), constrained: false)
        #expect(state.cropSelection == rect(10, 10, 50, 50))
        state.escape()
        #expect(state.cropSelection == chosen)

        // With none before, none after.
        let fresh = makeState()
        fresh.selectTool(.crop)
        fresh.pointerDown(at: point(10, 10))
        fresh.pointerDragged(to: point(60, 60), constrained: false)
        fresh.escape()
        #expect(fresh.cropSelection == nil)

        // Not in a drag, Esc leaves the selection alone: the crop has no keys.
        state.escape()
        #expect(state.cropSelection == chosen)
    }

    @Test("what is chosen is not a step, and does not end what could be redone")
    func notAStep() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(80, 80))
        state.undo()
        #expect(state.canRedo)
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        drag(state, from: point(200, 140), to: point(230, 150))
        #expect(state.canRedo)
        #expect(!state.canUndo)
        state.cancelCrop()
        #expect(state.canRedo)
    }

    // MARK: ✓ and ✕

    @Test("✓ cuts the picture to the selection as one step, and the tool from before is back")
    func applying() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        state.applyCrop()
        #expect(state.crop == chosen)
        #expect(state.picture == chosen)
        #expect(state.cropSelection == nil)
        #expect(state.tool == .rectangle)
        #expect(state.canUndo)
        state.undo()
        #expect(state.crop == nil)
        #expect(!state.canUndo)
    }

    @Test("✓ goes to whole pixels")
    func applyingAligned() {
        let state = makeState(pixelScale: 2)
        state.selectTool(.crop)
        drag(state, from: point(10.2, 20.6), to: point(60.6, 50.7))
        state.applyCrop()
        #expect(state.crop == rect(10, 20.5, 50.5, 30))
    }

    @Test("✓ on a selection as large as the picture cuts nothing, is no step, and leaves the tool")
    func applyingTheWhole() {
        let state = makeState()
        state.selectTool(.ellipse)
        state.selectTool(.crop)
        drag(state, from: point(-5, -5), to: point(405, 305))
        #expect(state.cropSelection == rect(0, 0, 400, 300))
        state.applyCrop()
        #expect(state.crop == nil)
        #expect(!state.canUndo)
        #expect(state.cropSelection == nil)
        #expect(state.tool == .ellipse)
    }

    @Test("✕ gives the selection up, changes nothing else, and the tool from before is back")
    func cancelling() {
        let state = makeState()
        state.selectTool(.text)
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        state.cancelCrop()
        #expect(state.cropSelection == nil)
        #expect(state.crop == nil)
        #expect(state.tool == .text)
        #expect(!state.canUndo)

        // With a crop already there, it stays.
        state.crop(to: chosen)
        state.selectTool(.crop)
        drag(state, from: point(150, 100), to: point(250, 180))
        state.cancelCrop()
        #expect(state.crop == chosen)
        #expect(state.tool == .text)
    }

    @Test("another tool takes the selection with it, and cuts nothing")
    func anotherTool() {
        let state = stateWithSelection()
        state.selectTool(.arrow)
        #expect(state.cropSelection == nil)
        #expect(state.crop == nil)
        #expect(state.tool == .arrow)
        #expect(!state.canUndo)
    }

    @Test("the crop tool again keeps the selection, and the tool to go back to is the same")
    func sameToolAgain() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        state.selectTool(.crop)
        #expect(state.cropSelection == chosen)
        state.cancelCrop()
        #expect(state.tool == .rectangle)
    }

    @Test("✓ and ✕ do nothing with another tool on")
    func onlyWithTheTool() {
        let state = makeState()
        state.selectTool(.arrow)
        state.applyCrop()
        state.cancelCrop()
        #expect(state.tool == .arrow)
        #expect(state.crop == nil)
        #expect(!state.canUndo)
    }

    @Test("with no selection ✓ and ✕ only leave the tool")
    func withoutSelection() {
        let state = makeState()
        state.selectTool(.text)
        state.selectTool(.crop)
        state.applyCrop()
        #expect(state.tool == .text)
        #expect(state.crop == nil)
        #expect(!state.canUndo)

        state.selectTool(.crop)
        state.cancelCrop()
        #expect(state.tool == .text)
    }

    @Test("a new drag outside the old crop replaces it in original image coordinates")
    func afterCropping() {
        let state = makeState(pixelScale: 2)
        state.crop(to: chosen)
        state.selectTool(.crop)
        #expect(state.cropSelection == chosen)
        drag(state, from: point(10.2, 20.3), to: point(350, 260))
        state.applyCrop()
        let wider = rect(10, 20.5, 340, 239.5)
        #expect(state.crop == wider)
        state.selectTool(.crop)
        drag(state, from: point(350, 260), to: point(240, 160))
        state.undo()
        #expect(state.cropSelection == chosen)
        #expect(state.crop == chosen)
        state.undo()
        #expect(state.cropSelection == nil)
        state.redo()
        #expect(state.cropSelection == chosen)
        state.redo()
        #expect(state.cropSelection == wider)
        state.cancelCrop()
        #expect(state.frame == wider)
    }

    @Test("cancel, switching tools and a pixel-equivalent crop preserve redo")
    func recropKeepsRedo() {
        let state = makeState()
        state.crop(to: chosen)
        state.crop(to: rect(0, 0, 330, 270))
        state.undo()
        state.selectTool(.crop)
        drag(state, from: point(300, 200), to: point(350, 280))
        state.cancelCrop()
        #expect(state.frame == chosen)
        state.selectTool(.crop)
        drag(state, from: point(300, 200), to: point(360, 270))
        state.selectTool(.arrow)
        #expect(state.frame == chosen)
        state.selectTool(.crop)
        drag(state, from: point(300, 200), to: point(300.2, 200.2))
        state.applyCrop()
        #expect(state.canRedo)
        state.redo()
        #expect(state.crop == rect(0, 0, 330, 270))
        state.undo()
        state.selectTool(.crop)
        drag(state, from: point(300, 200), to: point(330, 240))
        state.applyCrop()
        #expect(!state.canRedo)
    }

    @Test("expanding after drawing keeps annotations, numbering and watermark through history")
    func recropKeepsAnnotations() {
        let state = makeState()
        state.selectTool(.step)
        drag(state, from: point(20, 30), to: point(75, 60))
        state.crop(to: chosen)
        state.selectTool(.arrow)
        drag(state, from: point(120, 110), to: point(220, 150))
        state.selectTool(.step)
        drag(state, from: point(260, 150), to: point(260, 150))
        state.watermarkTextLive("Review")
        state.endWatermarkText()
        let marks = state.annotations
        #expect(marks.count == 3)
        #expect(marks.last?.number == 2)
        state.selectTool(.crop)
        drag(state, from: chosen.origin, to: point(5, 10))
        state.applyCrop()
        #expect(state.crop == rect(5, 10, 295, 190))
        #expect(state.annotations == marks)
        state.undo()
        #expect(state.crop == chosen)
        #expect(state.annotations == marks)
        #expect(state.watermark.text == "Review")
        state.redo()
        #expect(state.annotations == marks)
        #expect(state.crop == rect(5, 10, 295, 190))
    }

    @Test("a nudge crosses the old crop, while pasting uses the committed picture")
    func recropNudgeAndPaste() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(5, 5), to: point(45, 45))
        state.copySelection()
        state.crop(to: chosen)
        state.selectTool(.crop)
        #expect(state.nudge(by: CGSize(width: -1, height: 0)))
        #expect(state.cropSelection == chosen.offsetBy(dx: -1, dy: 0))
        state.paste()
        #expect(state.tool == .select)
        #expect(state.cropSelection == nil)
        #expect(state.frame == chosen)
        let pasted = try #require(state.selectedAnnotation)
        #expect(chosen.contains(pasted.box))
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.crop == chosen)
    }

    // MARK: What ends a selection

    @Test("an undo or a redo gives the selection up, and the crop tool stays")
    func undoGivesUp() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(80, 80))
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(state.cropSelection == nil)
        #expect(state.tool == .crop)

        drag(state, from: point(100, 80), to: point(300, 200))
        state.redo()
        #expect(state.annotations.count == 1)
        #expect(state.cropSelection == nil)
        #expect(state.tool == .crop)
    }

    @Test("a paste leaves the crop tool and takes the selection with it")
    func pasting() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(80, 80))
        state.copySelection()
        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        state.paste()
        #expect(state.tool == .select)
        #expect(state.cropSelection == nil)
        #expect(state.annotations.count == 2)
    }

    @Test("a text that is being typed ends when the crop is chosen")
    func typing() {
        let state = makeState()
        state.selectTool(.text)
        state.pointerDown(at: point(50, 50))
        state.pointerUp(at: point(50, 50), constrained: false)
        state.textChanged(to: "hi")
        state.selectTool(.crop)
        #expect(state.textEditing == nil)
        #expect(state.annotations.count == 1)
        #expect(state.tool == .crop)
    }

    @Test("nothing is chosen or cut while Copy or Save is on")
    func notWhileBusy() {
        let state = stateWithSelection()
        state.beginExport()
        state.pointerDown(at: point(10, 10))
        state.pointerDragged(to: point(60, 60), constrained: false)
        state.pointerUp(at: point(60, 60), constrained: false)
        #expect(state.cropSelection == chosen)
        state.applyCrop()
        #expect(state.crop == nil)
        state.cancelCrop()
        #expect(state.tool == .crop)
        #expect(state.cropSelection == chosen)

        state.endExport()
        state.applyCrop()
        #expect(state.crop == chosen)
    }

    @Test("Copy or Save in the middle of a drag puts the selection back")
    func exportInTheMiddleOfADrag() {
        let state = stateWithSelection()
        state.pointerDown(at: point(10, 10))
        state.pointerDragged(to: point(60, 60), constrained: false)
        state.beginExport()
        #expect(state.cropSelection == chosen)
        state.endExport()
    }

    // MARK: What it tells

    @Test("the selection says it changed, with what it was and what it is, and not when it did not")
    func changes() {
        let state = makeState()
        var heard: [EditorState.CropSelectionChange] = []
        let subscription = state.cropSelectionChanges.sink { heard.append($0) }
        defer { subscription.cancel() }

        state.selectTool(.crop)
        drag(state, from: point(100, 80), to: point(300, 200))
        drag(state, from: point(200, 140), to: point(210, 150))
        drag(state, from: point(205, 145), to: point(205, 145))
        state.cancelCrop()
        #expect(
            heard == [
                .init(before: nil, after: chosen),
                .init(before: chosen, after: rect(110, 90, 200, 120)),
                .init(before: rect(110, 90, 200, 120), after: nil),
            ])
    }
}
