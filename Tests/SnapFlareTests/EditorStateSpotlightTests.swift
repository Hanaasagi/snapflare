import Combine
import CoreGraphics
import Testing

@testable import SnapFlare

/// The rules of the spotlight in the state of the editor (F-005, M10.1): it is drawn like a
/// rectangle, it has a dim and nothing else of the style, and all the spotlights of a picture
/// have the same dim, because the dim is one layer over the picture with a hole for each of them.
@MainActor
@Suite("EditorStateSpotlight")
struct EditorStateSpotlightTests {
    private func makeState() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func drag(_ state: EditorState, from start: CGPoint, to end: CGPoint) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: false)
        state.pointerUp(at: end, constrained: false)
    }

    /// A spotlight over the box from (50, 40) to (250, 160).
    private func drawFirst(_ state: EditorState) {
        state.selectTool(.spotlight)
        drag(state, from: point(50, 40), to: point(250, 160))
    }

    /// A spotlight over the box from (280, 200) to (380, 280).
    private func drawSecond(_ state: EditorState) {
        state.selectTool(.spotlight)
        drag(state, from: point(280, 200), to: point(380, 280))
    }

    private func dims(_ state: EditorState) -> [SpotlightDim] {
        state.annotations.filter { $0.kind == .spotlight }.map(\.style.dim)
    }

    /// How many steps of the history there are: they are undone one by one.
    private func steps(_ state: EditorState) -> Int {
        var count = 0
        while state.canUndo {
            state.undo()
            count += 1
        }
        return count
    }

    // MARK: Drawing

    @Test("a drag with the spotlight tool draws a spotlight with the medium dim, and selects it")
    func drawing() throws {
        let state = makeState()
        drawFirst(state)
        let made = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(made.kind == .spotlight)
        #expect(made.box == CGRect(x: 50, y: 40, width: 200, height: 120))
        #expect(made.style.dim == .medium)
        #expect(state.selection == made.id)
        #expect(state.attributes == .controls(kind: .spotlight, style: made.style))
        #expect(state.canUndo)
    }

    @Test("a click draws none, and a drag in any direction draws the same box")
    func clickAndDirection() throws {
        let state = makeState()
        state.selectTool(.spotlight)
        drag(state, from: point(50, 40), to: point(52, 41))
        #expect(state.annotations.isEmpty)
        drag(state, from: point(250, 160), to: point(50, 40))
        let made = try #require(state.annotations.first)
        #expect(made.box == CGRect(x: 50, y: 40, width: 200, height: 120))
    }

    @Test("the spotlight tool has no color, no width and no fill to set, only the dim")
    func onlyTheDim() {
        let state = makeState()
        drawFirst(state)
        let before = state.annotations
        state.setColor(.blue)
        state.setWidth(.thick)
        state.setFilled(true)
        state.setEffect(.blur)
        #expect(state.annotations == before)
        #expect(state.toolStyle(of: .spotlight) == AnnotationStyle())
        #expect(steps(state) == 1)
    }

    // MARK: One dim for all of them

    @Test("a second spotlight has the dim of the first, whatever the tool was left with")
    func secondTakesTheDim() {
        let state = makeState()
        drawFirst(state)
        state.setDim(.strong)
        #expect(dims(state) == [.strong])
        // Undoing the change takes the dim back on the picture, and not in the tool's memory.
        state.undo()
        #expect(dims(state) == [.medium])
        #expect(state.toolStyle(of: .spotlight).dim == .medium)
        drawSecond(state)
        #expect(dims(state) == [.medium, .medium])
    }

    @Test("the dim is the tool's while there is no spotlight, and what the next one starts with")
    func noSpotlightYet() {
        let state = makeState()
        state.selectTool(.spotlight)
        state.setDim(.weak)
        #expect(!state.canUndo, "a dim with nothing to dim is no step of the history")
        #expect(
            state.attributes == .controls(kind: .spotlight, style: state.toolStyle(of: .spotlight)))
        #expect(state.toolStyle(of: .spotlight).dim == .weak)
        drawFirst(state)
        #expect(dims(state) == [.weak])
    }

    @Test("changing the dim changes all the spotlights and the tool, in one step of the history")
    func setDimForAll() {
        let state = makeState()
        drawFirst(state)
        drawSecond(state)
        state.setDim(.strong)
        #expect(dims(state) == [.strong, .strong])
        #expect(state.toolStyle(of: .spotlight).dim == .strong)
        #expect(state.attributes == .controls(kind: .spotlight, style: state.annotations[1].style))

        state.undo()
        #expect(dims(state) == [.medium, .medium])
        state.redo()
        #expect(dims(state) == [.strong, .strong])
        // Two spotlights and the dim: three steps.
        #expect(steps(state) == 3)
    }

    @Test("the annotations that are not spotlights are left as they are when the dim changes")
    func othersStay() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(20, 20), to: point(120, 80))
        drawFirst(state)
        state.selectTool(.arrow)
        drag(state, from: point(300, 30), to: point(360, 90))
        drawSecond(state)
        let others = state.annotations.filter { $0.kind != .spotlight }
        #expect(others.count == 2)

        state.setDim(.weak)
        #expect(dims(state) == [.weak, .weak])
        #expect(state.annotations.filter { $0.kind != .spotlight } == others)
    }

    @Test("the same dim again is no step, and neither is a dim with nothing selected to change")
    func noChangeNoStep() {
        let state = makeState()
        drawFirst(state)
        state.setDim(.medium)
        #expect(steps(state) == 1)

        let other = makeState()
        drawFirst(other)
        other.selectTool(.select)
        // Nothing is selected and the tool selects: the bar has no dim to show.
        other.setDim(.strong)
        #expect(dims(other) == [.medium])
        #expect(steps(other) == 1)
    }

    @Test("with another annotation selected the dim is not changed")
    func anotherKindSelected() {
        let state = makeState()
        drawFirst(state)
        state.selectTool(.rectangle)
        drag(state, from: point(60, 180), to: point(140, 240))
        #expect(state.selectedAnnotation?.kind == .rectangle)
        state.setDim(.strong)
        #expect(dims(state) == [.medium])
        #expect(state.toolStyle(of: .spotlight).dim == .medium)
        #expect(steps(state) == 2)
    }

    @Test("with the tool on and nothing selected the dim changes all the spotlights")
    func toolOnNothingSelected() {
        let state = makeState()
        drawFirst(state)
        drawSecond(state)
        state.escape()
        #expect(state.selection == nil)
        state.setDim(.weak)
        #expect(dims(state) == [.weak, .weak])
    }

    @Test("the dim is not changed in the middle of a drag")
    func notWhileDragging() {
        let state = makeState()
        drawFirst(state)
        state.pointerDown(at: point(280, 200))
        state.pointerDragged(to: point(380, 280), constrained: false)
        state.setDim(.strong)
        state.pointerUp(at: point(380, 280), constrained: false)
        #expect(dims(state) == [.medium, .medium])
        #expect(state.toolStyle(of: .spotlight).dim == .medium)
    }

    @Test("what is left when the first spotlight is deleted keeps the dim, and so does the tool")
    func deleting() {
        let state = makeState()
        drawFirst(state)
        drawSecond(state)
        state.setDim(.strong)

        // The first one, by its border.
        state.selectTool(.select)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(50, 100), constrained: false)
        #expect(state.selection == state.annotations.first?.id)
        state.deleteSelection()
        #expect(dims(state) == [.strong])
        #expect(state.toolStyle(of: .spotlight).dim == .strong)

        // And the last one: the tool remembers what it was set to.
        state.pointerDown(at: point(280, 240))
        state.pointerUp(at: point(280, 240), constrained: false)
        state.deleteSelection()
        #expect(state.annotations.isEmpty)
        #expect(state.toolStyle(of: .spotlight).dim == .strong)
        drawFirst(state)
        #expect(dims(state) == [.strong])
    }

    @Test("with the first spotlight gone, its hole is dark again and the layer is the next one's")
    func deletingTheFirstClosesItsHole() throws {
        let state = makeState()
        drawFirst(state)
        drawSecond(state)
        let shot = Shot(
            image: TestImages.flat(width: 400, height: 300, red: 0.5, green: 0.5, blue: 0.5),
            scale: 1)
        func picture() throws -> RenderedImage {
            RenderedImage(try #require(Renderer.render(shot, annotations: state.annotations)).image)
        }
        // Half of the gray is 128 and the medium dim leaves 57 of it.
        func isLit(_ picture: RenderedImage, _ column: Int, _ row: Int) -> Bool {
            picture.pixel(column: column, row: row).red > 100
        }

        let both = try picture()
        #expect(isLit(both, 150, 100), "inside the first hole")
        #expect(isLit(both, 330, 240), "inside the second hole")
        #expect(!isLit(both, 20, 20), "outside both")

        state.selectTool(.select)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(50, 100), constrained: false)
        #expect(state.selection == state.annotations.first?.id)
        state.deleteSelection()

        let second = try picture()
        #expect(!isLit(second, 150, 100), "the hole of the deleted one is dim again")
        #expect(isLit(second, 330, 240), "inside the hole that is left")
        #expect(!isLit(second, 20, 20), "outside it")
    }

    @Test("a pasted spotlight takes the dim of the others, or keeps its own when it is alone")
    func pasting() {
        let state = makeState()
        drawFirst(state)
        state.copySelection()
        state.setDim(.strong)
        state.paste()
        #expect(dims(state) == [.strong, .strong])

        // Nothing is left to share a dim with: the copy has the one it was made with. The first
        // is picked by its left edge, and the pasted one, 20 points to the right and down, by its.
        state.selectTool(.select)
        for edge in [point(50, 100), point(70, 120)] {
            state.pointerDown(at: edge)
            state.pointerUp(at: edge, constrained: false)
            state.deleteSelection()
        }
        #expect(dims(state).isEmpty)
        state.paste()
        #expect(dims(state) == [.medium])
    }

    // MARK: Hitting, moving, resizing

    @Test("a spotlight is picked by its border, and not inside or in the dim outside")
    func picking() {
        let state = makeState()
        drawFirst(state)
        state.selectTool(.select)
        func click(_ x: CGFloat, _ y: CGFloat) -> Bool {
            state.pointerDown(at: point(x, y))
            state.pointerUp(at: point(x, y), constrained: false)
            return state.selection != nil
        }
        #expect(!click(150, 100), "inside")
        #expect(!click(350, 250), "in the dim")
        #expect(click(50, 100), "on the border")
    }

    @Test("what is under a spotlight can be picked through it")
    func throughIt() throws {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(100, 80), to: point(200, 140))
        drawFirst(state)
        state.selectTool(.select)
        state.pointerDown(at: point(100, 110))
        state.pointerUp(at: point(100, 110), constrained: false)
        #expect(state.selectedAnnotation?.kind == .rectangle)
    }

    @Test("a spotlight is moved by its border, and resized by a handle, in one step each")
    func movingAndResizing() throws {
        let state = makeState()
        drawFirst(state)
        // By a corner.
        drag(state, from: point(50, 40), to: point(30, 20))
        #expect(state.annotations[0].box == CGRect(x: 30, y: 20, width: 220, height: 140))
        // Let go of the selection and take hold of the edge: it moves.
        state.selectTool(.select)
        state.pointerDown(at: point(30, 90))
        state.pointerDragged(to: point(40, 100), constrained: false)
        state.pointerUp(at: point(40, 100), constrained: false)
        #expect(state.annotations[0].box == CGRect(x: 40, y: 30, width: 220, height: 140))
        #expect(steps(state) == 3)
    }

    // MARK: What the canvas draws again

    @Test("the canvas draws all of the picture again when a spotlight begins and when it ends")
    func draftChanges() {
        let state = makeState()
        var changes: [EditorState.DraftChange] = []
        let subscription = state.draftChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        state.selectTool(.spotlight)
        state.pointerDown(at: point(50, 40))
        state.pointerDragged(to: point(100, 80), constrained: false)
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.pointerUp(at: point(150, 100), constrained: false)

        let image = CGRect(x: 0, y: 0, width: 400, height: 300)
        let padding = EditorGeometry.canvasPadding
        let canvas = image.offsetBy(dx: padding, dy: padding)
        func dirty(_ change: EditorState.DraftChange) -> CGRect? {
            EditorCanvasView.dirtyRect(from: change.before, to: change.after, magnification: 1)
        }
        let first = changes.first.flatMap(dirty)
        #expect(first?.contains(canvas) == true, "begins")
        // While it is dragged only the two boxes change: the box it was and the box it is.
        let middle = changes.dropFirst().first.flatMap(dirty)
        #expect(middle != nil && middle?.contains(canvas) == false, "grows")
        let last = changes.last.flatMap(dirty)
        #expect(last?.contains(canvas) == true, "ends")
    }
}
