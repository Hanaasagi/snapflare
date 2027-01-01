import Combine
import CoreGraphics
import Testing

@testable import SnapFlare

/// What a crop is to the state of the editor (F-005, M10.2): a rectangle of the screenshot that
/// the picture is cut to. The annotations do not change; what they are kept inside, what they hit,
/// the zoom that fits and the history all go by the picture.
@MainActor
@Suite("EditorStateCrop")
struct EditorStateCropTests {
    private let whole = CGRect(x: 0, y: 0, width: 400, height: 300)

    private func makeState(
        size: CGSize = CGSize(width: 400, height: 300),
        viewport: CGSize = CGSize(width: 800, height: 600),
        pixelScale: CGFloat = 1
    ) -> EditorState {
        EditorState(imageSize: size, viewport: viewport, pixelScale: pixelScale)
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

    // MARK: The picture

    @Test("with no crop the picture is the whole screenshot")
    func noCrop() {
        let state = makeState()
        #expect(state.crop == nil)
        #expect(state.picture == whole)
        #expect(!state.hasEdits)
    }

    @Test("a crop is the picture, and a step of the history")
    func cropping() {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.crop == rect(100, 50, 200, 150))
        #expect(state.picture == rect(100, 50, 200, 150))
        #expect(state.hasEdits)
        #expect(state.canUndo)
        #expect(!state.canRedo)
    }

    @Test("the edges go to the nearest pixel lines of the screenshot")
    func alignedToPixels() {
        let state = makeState(size: CGSize(width: 200, height: 150), pixelScale: 2)
        state.crop(to: rect(10.2, 20.6, 50.4, 30.1))
        #expect(state.crop == rect(10, 20.5, 50.5, 30))
    }

    @Test("a rectangle that is not in the picture is cut to it")
    func insideThePicture() {
        let state = makeState()
        state.crop(to: rect(-50, -50, 300, 200))
        #expect(state.crop == rect(0, 0, 250, 150))
    }

    @Test("a rectangle as large as the picture is no crop and no step")
    func theWholePicture() {
        let state = makeState()
        state.crop(to: whole)
        #expect(state.crop == nil)
        #expect(!state.canUndo)
        #expect(!state.hasEdits)
        state.crop(to: rect(-10, -10, 500, 400))
        #expect(state.crop == nil)
        #expect(!state.canUndo)
    }

    @Test("a replacement crop can grow all the way to the original screenshot")
    func croppingAgain() {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.crop(to: rect(150, 80, 100, 60))
        #expect(state.crop == rect(150, 80, 100, 60))
        // Restoring the entire image removes the crop in one step.
        state.crop(to: rect(0, 0, 400, 300))
        #expect(state.crop == nil)
        #expect(!state.hasEdits)
        state.undo()
        #expect(state.crop == rect(150, 80, 100, 60))
        state.undo()
        #expect(state.crop == rect(100, 50, 200, 150))
        state.undo()
        #expect(state.crop == nil)
        #expect(!state.canUndo)
    }

    @Test("a crop that is the picture again does not make a step")
    func samePictureAgain() {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.crop(to: rect(100, 50, 200, 150))
        state.undo()
        #expect(state.crop == nil)
    }

    // MARK: History

    @Test("undo takes the crop back and redo puts it on again")
    func undoRedo() {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.undo()
        #expect(state.crop == nil)
        #expect(state.picture == whole)
        #expect(!state.hasEdits)
        #expect(state.canRedo)
        state.redo()
        #expect(state.crop == rect(100, 50, 200, 150))
        #expect(state.hasEdits)
        #expect(!state.canRedo)
    }

    @Test("a step takes the annotations and the crop back together")
    func annotationsAndCrop() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(120, 60), to: point(200, 120))
        state.crop(to: rect(100, 50, 200, 150))
        drag(state, from: point(220, 70), to: point(280, 130))
        #expect(state.annotations.count == 2)

        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.crop == rect(100, 50, 200, 150))
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.crop == nil)
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)

        state.redo()
        state.redo()
        #expect(state.annotations.count == 1)
        #expect(state.crop == rect(100, 50, 200, 150))
        state.redo()
        #expect(state.annotations.count == 2)
        #expect(!state.canRedo)
    }

    @Test("a new change ends what could be redone, a crop among them")
    func newChangeEndsRedo() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.crop(to: rect(100, 50, 200, 150))
        state.undo()
        #expect(state.canRedo)
        drag(state, from: point(20, 20), to: point(80, 80))
        #expect(!state.canRedo)

        state.undo()
        state.crop(to: rect(10, 10, 100, 100))
        #expect(!state.canRedo)
    }

    @Test("deleting, pasting and changing a look keep the crop as it is")
    func otherStepsKeepTheCrop() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(120, 60), to: point(200, 120))
        state.crop(to: rect(100, 50, 200, 150))
        state.setColor(.blue)
        state.deleteSelection()
        #expect(state.annotations.isEmpty)
        state.undo()
        #expect(state.annotations.count == 1)
        #expect(state.crop == rect(100, 50, 200, 150))
        state.undo()
        #expect(state.crop == rect(100, 50, 200, 150))
        state.undo()
        #expect(state.crop == nil)
    }

    @Test("what is worth keeping is an annotation of the user's or a crop")
    func hasEdits() {
        let state = makeState()
        #expect(!state.hasEdits)
        state.selectTool(.rectangle)
        drag(state, from: point(120, 60), to: point(200, 120))
        #expect(state.hasEdits)
        state.undo()
        #expect(!state.hasEdits)
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.hasEdits)
        state.undo()
        #expect(!state.hasEdits)

        // The regions of the automatic mosaic that nobody touched are not a loss.
        state.addAutoRegions([rect(10, 10, 50, 50)])
        #expect(!state.hasEdits)
    }

    // MARK: The pictures that the history gives

    @Test("the picture says it changed, with what it was and what it is")
    func pictureChanges() {
        let state = makeState()
        var changes: [EditorState.PictureChange] = []
        let subscription = state.pictureChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        state.crop(to: rect(100, 50, 200, 150))
        state.crop(to: rect(100, 50, 200, 150))
        state.undo()
        state.redo()
        #expect(
            changes == [
                .init(before: whole, after: rect(100, 50, 200, 150)),
                .init(before: rect(100, 50, 200, 150), after: whole),
                .init(before: whole, after: rect(100, 50, 200, 150)),
            ])
    }

    // MARK: Inside the picture

    @Test("what is drawn is kept in the picture")
    func drawingInside() throws {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.rectangle)
        drag(state, from: point(20, 10), to: point(380, 290))
        let box = try #require(state.annotations.last).box
        #expect(box == rect(100, 50, 200, 150))

        state.selectTool(.arrow)
        drag(state, from: point(110, 60), to: point(390, 20))
        let arrow = try #require(state.annotations.last)
        #expect(arrow.start == point(110, 60))
        #expect(arrow.end == point(300, 50))
    }

    @Test("a stroke keeps its points in the picture")
    func strokeInside() throws {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.pen)
        state.pointerDown(at: point(90, 40))
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.pointerDragged(to: point(500, 100), constrained: false)
        state.pointerUp(at: point(500, 500), constrained: false)
        let pen = try #require(state.annotations.last)
        let points = pen.points
        let picture = state.picture
        #expect(
            points.allSatisfy {
                (picture.minX...picture.maxX).contains($0.x)
                    && (picture.minY...picture.maxY).contains($0.y)
            })
        #expect(points.first == point(100, 50))
        #expect(points.last == point(300, 200))
    }

    @Test("a text begins at the edge of the picture, not at the edge of the screenshot")
    func textInside() throws {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.text)
        state.pointerDown(at: point(10, 10))
        state.pointerUp(at: point(10, 10), constrained: false)
        let editing = try #require(state.textEditing)
        #expect(editing.annotation.start == point(100, 50))
        state.textChanged(to: "hi")
        state.endTextEditing()
        #expect(state.annotations.last?.start == point(100, 50))
    }

    @Test("moving and resizing stop at the edge of the picture")
    func movingInside() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(150, 80), to: point(220, 130))
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.select)
        // Taken by its edge, to the far left and up.
        state.pointerDown(at: point(150, 100))
        state.pointerDragged(to: point(-500, -500), constrained: false)
        state.pointerUp(at: point(-500, -500), constrained: false)
        #expect(try #require(state.annotations.last).box.origin == point(100, 50))

        // By its bottom right corner, out of the picture.
        let box = try #require(state.annotations.last).box
        state.pointerDown(at: point(box.maxX, box.maxY))
        state.pointerDragged(to: point(900, 900), constrained: false)
        state.pointerUp(at: point(900, 900), constrained: false)
        #expect(try #require(state.annotations.last).box == rect(100, 50, 200, 150))
    }

    @Test("an annotation that is across the edge of the picture is brought into it when moved")
    func movingAcrossTheEdge() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(60, 60), to: point(220, 180))
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.select)
        // Taken by its right side, which is in the picture. The first step of the drag gets the
        // 40 points that were outside on the left in, and not just the one point of the step.
        state.pointerDown(at: point(220, 120))
        state.pointerDragged(to: point(221, 120), constrained: false)
        state.pointerUp(at: point(221, 120), constrained: false)
        #expect(try #require(state.annotations.last).box == rect(100, 60, 160, 120))
    }

    @Test("a paste is kept in the picture")
    func pasteInside() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(250, 150), to: point(300, 200))
        state.crop(to: rect(100, 50, 200, 150))
        state.copySelection()
        state.paste()
        let pasted = try #require(state.annotations.last)
        #expect(pasted.box.maxX <= 300)
        #expect(pasted.box.maxY <= 200)
        #expect(pasted.box.size == CGSize(width: 50, height: 50))
    }

    @Test("what the automatic mosaic found is looked for in the whole screenshot")
    func autoRegions() {
        let state = makeState()
        state.crop(to: rect(100, 50, 200, 150))
        let added = state.addAutoRegions([rect(10, 10, 50, 50), rect(120, 70, 40, 40)])
        #expect(added == 2)
        #expect(state.annotations.first?.box == rect(10, 10, 50, 50))
    }

    // MARK: What can be hit

    @Test("an annotation that is all outside the picture is not hit, and one that is partly in is")
    func hitting() throws {
        let state = makeState()
        state.selectTool(.arrow)
        drag(state, from: point(20, 20), to: point(80, 20))
        drag(state, from: point(60, 100), to: point(200, 100))
        state.crop(to: rect(100, 50, 200, 150))
        state.selectTool(.select)

        state.pointerDown(at: point(50, 20))
        state.pointerUp(at: point(50, 20), constrained: false)
        #expect(state.selection == nil)

        state.pointerDown(at: point(150, 100))
        state.pointerUp(at: point(150, 100), constrained: false)
        #expect(state.selection == state.annotations.last?.id)
    }

    @Test("an annotation that only touches the picture from outside is still hit where its line is")
    func touchingTheEdge() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 80), to: point(100, 160))
        // Its right side is on the left edge of the picture, and a line is centered on the edge
        // of its box: half of the line is in the picture, and is seen.
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.selection != nil)

        state.selectTool(.select)
        state.pointerDown(at: point(250, 100))
        state.pointerUp(at: point(250, 100), constrained: false)
        #expect(state.selection == nil)
        state.pointerDown(at: point(101, 120))
        state.pointerUp(at: point(101, 120), constrained: false)
        #expect(state.selection == state.annotations.last?.id)
    }

    @Test("a text that is wholly outside the picture is not taken up again, a new one begins")
    func textOutside() throws {
        let state = makeState()
        state.selectTool(.text)
        state.pointerDown(at: point(20, 20))
        state.pointerUp(at: point(20, 20), constrained: false)
        state.textChanged(to: "hi")
        state.endTextEditing()
        let old = try #require(state.annotations.last)
        state.crop(to: rect(100, 50, 200, 150))

        // The press is on the box of the old text, in the margin around the picture.
        state.pointerDown(at: point(22, 22))
        state.pointerUp(at: point(22, 22), constrained: false)
        let editing = try #require(state.textEditing)
        #expect(editing.annotation.id != old.id)
        #expect(editing.annotation.text.isEmpty)
        #expect(editing.annotation.start == point(100, 50))
    }

    @Test("an annotation that is not in the picture any more is not selected")
    func selectionGoes() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(80, 80))
        #expect(state.selection != nil)
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.selection == nil)

        // The same by undo and redo: the crop comes back, and the rectangle is selected now.
        state.undo()
        state.selectTool(.select)
        state.pointerDown(at: point(20, 50))
        state.pointerUp(at: point(20, 50), constrained: false)
        #expect(state.selection != nil)
        state.redo()
        #expect(state.crop == rect(100, 50, 200, 150))
        #expect(state.selection == nil)
    }

    @Test("an annotation that is partly in the picture stays selected")
    func selectionStays() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(60, 60), to: point(160, 120))
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.selection != nil)
    }

    // MARK: The zoom

    @Test("a zoom that fits follows the picture, and one that was chosen does not")
    func zoom() {
        let state = makeState(
            size: CGSize(width: 2000, height: 1000), viewport: CGSize(width: 800, height: 500))
        let before = state.zoom.scale
        #expect(before < 0.5)

        state.crop(to: rect(0, 0, 400, 200))
        #expect(state.zoom.mode == .fit)
        #expect(
            state.zoom.scale
                == EditorGeometry.fitScale(
                    imageSize: CGSize(width: 400, height: 200),
                    viewport: CGSize(width: 800, height: 500)))
        #expect(state.zoom.scale == 1)

        state.undo()
        #expect(state.zoom.scale == before)

        state.userZoomed(to: 2)
        state.crop(to: rect(0, 0, 400, 200))
        #expect(state.zoom == .fixed(2))
        state.undo()
        #expect(state.zoom == .fixed(2))
    }

    @Test("to fit is to fit the picture, and so is the toggle")
    func fitting() {
        let state = makeState(
            size: CGSize(width: 2000, height: 1000), viewport: CGSize(width: 800, height: 500))
        state.crop(to: rect(0, 0, 1000, 500))
        let fit = state.zoom.scale
        state.actualSize()
        state.fitToWindow()
        #expect(state.zoom.scale == fit)
        state.toggleFit()
        #expect(state.zoom == .actualSize)
        state.toggleFit()
        #expect(state.zoom.scale == fit)

        state.viewportChanged(to: CGSize(width: 400, height: 250))
        #expect(
            state.zoom.scale
                == EditorGeometry.fitScale(
                    imageSize: CGSize(width: 1000, height: 500),
                    viewport: CGSize(width: 400, height: 250)))
    }

    // MARK: When it does not happen

    @Test("nothing is cropped while Copy or Save is on, or in the middle of a drag")
    func notNow() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.pointerDown(at: point(20, 20))
        state.pointerDragged(to: point(80, 80), constrained: false)
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.crop == nil)
        state.pointerUp(at: point(80, 80), constrained: false)

        state.beginExport()
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.crop == nil)
        state.endExport()
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.crop != nil)
    }

    @Test("a text that is being typed ends first, as a step of its own")
    func typingEnds() {
        let state = makeState()
        state.selectTool(.text)
        state.pointerDown(at: point(150, 100))
        state.pointerUp(at: point(150, 100), constrained: false)
        state.textChanged(to: "hello")
        state.crop(to: rect(100, 50, 200, 150))
        #expect(state.textEditing == nil)
        #expect(state.annotations.count == 1)
        #expect(state.crop != nil)

        state.undo()
        #expect(state.crop == nil)
        #expect(state.annotations.count == 1)
        state.undo()
        #expect(state.annotations.isEmpty)
    }
}
