import CoreGraphics
import Testing

@testable import SnapFlare

/// The marks of the editing of a selection in place (M10.7, F-014): the brackets and the bars that
/// the mouse takes the selection by, the frame and the handles of an annotation, and which of the
/// two is the active box. On the real state of the editor, with no window.
@MainActor
@Suite("QuickEditController, the marks")
struct QuickEditChromeTests {
    /// A display of 1000 × 700 points, with the origin of its own.
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)

    private func make(
        region: CGRect? = nil, tool: EditorTool = .arrow,
        scheduler: any Scheduler = ManualScheduler()
    ) -> QuickEditController {
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: region ?? selection,
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, scheduler: scheduler)
        controller.state.selectTool(tool)
        return controller
    }

    @Test func calloutInSelection() throws {
        let controller = make(tool: .text)
        let state = controller.state
        state.setTextBackground(.callout)
        let origin = CGPoint(x: 418, y: 451)
        controller.pointerDown(at: origin)
        controller.pointerUp(at: origin)
        state.textChanged(to: "这里")
        let typing = try #require(controller.layout.object)
        #expect(typing.typing && !controller.layout.showsFrameMarks)
        let chrome = ObjectChrome(
            of: typing.annotation, unit: 1, typing: typing.typing, visible: typing.visible)
        #expect(chrome.frame == nil && chrome.handles.map(\.handle) == [.calloutTip])
        let tip = try #require(chrome.handles.first?.center)
        #expect(selection.contains(tip))
        #expect(controller.cursor(at: tip) == .crosshair)
        controller.pointerDown(at: tip)
        let outside = CGPoint(x: 1000, y: 340)
        controller.pointerDragged(to: outside)
        #expect(controller.cursor(at: outside) == .crosshair)
        controller.pointerUp(at: outside)
        #expect(controller.region == selection)
        #expect(!state.isEditingText)
        let edge = CGPoint(x: selection.maxX, y: 340)
        #expect(state.selectedAnnotation?.callout?.point == edge)
        // Clicking the outer half of the handle is not a drag to the clamped point.
        let edgePress = CGPoint(x: selection.maxX + 3, y: 342)
        controller.pointerDown(at: edgePress)
        controller.pointerUp(at: edgePress)
        #expect(state.selectedAnnotation?.callout?.point == edge)
        let end = CGPoint(x: 363, y: 230)
        drag(controller, from: edge, to: end)
        #expect(state.selectedAnnotation?.callout?.point == end)
        #expect(state.selectedAnnotation?.start == origin)
        #expect(controller.region == selection)
        state.undo()
        #expect(state.annotations.first?.callout?.point == edge)
    }

    private func key(_ code: UInt16, _ modifiers: EditorKeyEvent.Modifiers = []) -> EditorKeyEvent {
        EditorKeyEvent(keyCode: code, characters: "", modifiers: modifiers)
    }

    private let left: UInt16 = 123
    private let right: UInt16 = 124
    private let down: UInt16 = 125
    private let up: UInt16 = 126

    private func drag(
        _ controller: QuickEditController, from: CGPoint, to: CGPoint, constrained: Bool = false,
        centered: Bool = false
    ) {
        controller.pointerDown(at: from)
        controller.pointerDragged(to: to, constrained: constrained, centered: centered)
        controller.pointerUp(at: to, constrained: constrained, centered: centered)
    }

    /// The select tool takes the rectangle that `drawRectangle` made, by its left edge.
    private func selectWithTheSelectTool(_ controller: QuickEditController) {
        controller.state.selectTool(.select)
        controller.pointerDown(at: CGPoint(x: 400, y: 340))
        controller.pointerUp(at: CGPoint(x: 400, y: 340))
        #expect(controller.state.selectedAnnotation != nil)
    }

    /// A rectangle drawn inside the selection, which is selected when it is done.
    private func drawRectangle(
        in controller: QuickEditController, from: CGPoint = CGPoint(x: 400, y: 300),
        to: CGPoint = CGPoint(x: 500, y: 380)
    ) {
        controller.state.selectTool(.rectangle)
        drag(controller, from: from, to: to)
        #expect(controller.state.selectedAnnotation != nil)
    }

    // MARK: The corners and the edges

    @Test("the selection shows its marks while nothing else is the active box")
    func marksAtRest() {
        let controller = make()

        let layout = controller.layout

        #expect(layout.showsFrameMarks)
        #expect(layout.activeMark == nil)
        #expect(!layout.isPressingMark)
        #expect(layout.object == nil)
    }

    @Test(
        "the mouse on a corner or an edge makes it the active mark, from outside the selection too")
    func hoveringAMark() {
        let controller = make()

        // 8 points outside the top left corner, and 5 outside the middle of the right edge.
        controller.pointerMoved(to: CGPoint(x: 292, y: 192))
        #expect(controller.layout.activeMark == .topLeft)
        controller.pointerMoved(to: CGPoint(x: 705, y: 350))
        #expect(controller.layout.activeMark == .right)
        controller.pointerMoved(to: CGPoint(x: 500, y: 350))
        #expect(controller.layout.activeMark == nil)
        controller.pointerMoved(to: CGPoint(x: 292, y: 192))
        controller.pointerLeft()
        #expect(controller.layout.activeMark == nil)
    }

    @Test("the views are told when the mark under the mouse changes, and not when it does not")
    func hoveringIsTold() {
        let controller = make()
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        controller.pointerMoved(to: CGPoint(x: 292, y: 192))
        #expect(told == 1)
        controller.pointerMoved(to: CGPoint(x: 294, y: 194))
        #expect(told == 1)
        controller.pointerMoved(to: CGPoint(x: 500, y: 350))
        #expect(told == 2)
    }

    @Test("a mark that is pressed is the active mark, and is pressed, as long as the mouse is down")
    func pressingAMark() {
        let controller = make()

        controller.pointerDown(at: CGPoint(x: 292, y: 192))
        controller.pointerDragged(to: CGPoint(x: 260, y: 160))
        let layout = controller.layout
        #expect(layout.activeMark == .topLeft)
        #expect(layout.isPressingMark)
        #expect(layout.showsFrameMarks)

        // The mouse is let go on the corner it took, which is where it is now.
        controller.pointerUp(at: CGPoint(x: 260, y: 160))
        #expect(!controller.layout.isPressingMark)
        #expect(controller.layout.activeMark == .topLeft)
        controller.pointerMoved(to: CGPoint(x: 500, y: 350))
        #expect(controller.layout.activeMark == nil)
    }

    @Test("a corner that is taken from outside it does not jump to the mouse")
    func cornerKeepsTheGrab() {
        let controller = make()

        // 12 points off the bottom right corner, which is at (700, 500).
        controller.pointerDown(at: CGPoint(x: 712, y: 512))
        controller.pointerDragged(to: CGPoint(x: 732, y: 522))
        controller.pointerUp(at: CGPoint(x: 732, y: 522))

        // The mouse went 20 across and 10 down, and so did the corner.
        #expect(controller.region == CGRect(x: 300, y: 200, width: 420, height: 310))
    }

    @Test("an edge that is taken from outside it does not jump either")
    func edgeKeepsTheGrab() {
        let controller = make()

        // 9 points outside the right edge, in the middle of it.
        controller.pointerDown(at: CGPoint(x: 709, y: 350))
        #expect(controller.isAdjusting)
        controller.pointerDragged(to: CGPoint(x: 739, y: 360))
        controller.pointerUp(at: CGPoint(x: 739, y: 360))

        // Along the edge nothing changes: the edge moves by what the mouse went across.
        #expect(controller.region == CGRect(x: 300, y: 200, width: 430, height: 300))
    }

    @Test("⇧ keeps the proportions that the selection had, and ⌥ keeps its middle")
    func modifiers() {
        let proportional = make()
        drag(
            proportional, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 800, y: 520),
            constrained: true)
        let shape = proportional.region
        #expect(abs(shape.width / shape.height - 400.0 / 300.0) < 0.02)
        #expect(shape.origin == CGPoint(x: 300, y: 200))

        let centered = make()
        drag(
            centered, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 720, y: 510), centered: true)
        #expect(centered.region.midX == 500)
        #expect(centered.region.midY == 350)
        #expect(centered.region.width == 440)
        #expect(centered.region.height == 320)
    }

    @Test("a corner that is taken past the opposite one turns the selection over, not away")
    func pastTheOppositeCorner() {
        let controller = make()

        drag(controller, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 200, y: 100))

        #expect(controller.region == CGRect(x: 200, y: 100, width: 100, height: 100))
    }

    /// A rectangle that is selected and has been moved by the arrow keys until its top left
    /// handle is out of the selection, on its left. Returns where that handle is.
    private func handleOutsideTheSelection(of controller: QuickEditController) throws -> CGPoint {
        drawRectangle(in: controller, from: CGPoint(x: 330, y: 230), to: CGPoint(x: 400, y: 300))
        for _ in 0..<4 { #expect(controller.handle(key(left, [.shift]))) }
        let drawn = try #require(controller.state.selectedAnnotation)
        let corner = try #require(
            ObjectChrome(of: drawn, unit: 1).handles.first { $0.handle == .topLeft }
        ).center
        #expect(corner.x < selection.minX && corner.y > selection.minY)
        return corner
    }

    // MARK: One box at a time

    @Test("an annotation that is selected is the active box: the selection has no marks")
    func annotationTakesTheMarks() {
        let controller = make()
        drawRectangle(in: controller)

        let layout = controller.layout

        #expect(!layout.showsFrameMarks)
        #expect(layout.object?.annotation.kind == .rectangle)
        #expect(layout.activeMark == nil)
    }

    @Test("an annotation that is being drawn is the active box too, and a stroke gives it back")
    func drawingTakesTheMarks() {
        let controller = make(tool: .rectangle)
        controller.pointerDown(at: CGPoint(x: 400, y: 300))
        controller.pointerDragged(to: CGPoint(x: 450, y: 340))
        #expect(!controller.layout.showsFrameMarks)
        controller.pointerUp(at: CGPoint(x: 450, y: 340))
        #expect(!controller.layout.showsFrameMarks)

        // A stroke is not selected when it is done: the selection has its marks again.
        let pen = make(tool: .pen)
        pen.pointerDown(at: CGPoint(x: 400, y: 300))
        pen.pointerDragged(to: CGPoint(x: 450, y: 340))
        #expect(!pen.layout.showsFrameMarks)
        pen.pointerUp(at: CGPoint(x: 450, y: 340))
        #expect(pen.state.selectedAnnotation == nil)
        #expect(pen.layout.showsFrameMarks)
    }

    @Test("a text that is typed is the active box")
    func typingTakesTheMarks() {
        let controller = make(tool: .text)

        controller.pointerDown(at: CGPoint(x: 400, y: 300))
        controller.pointerUp(at: CGPoint(x: 400, y: 300))

        #expect(controller.state.isEditingText)
        #expect(!controller.layout.showsFrameMarks)
    }

    @Test("the corners and the edges take no hold while an annotation is the active box")
    func cornersAreInert() {
        let controller = make()
        drawRectangle(in: controller)
        selectWithTheSelectTool(controller)
        let before = controller.region

        // On the corner of the selection, which is inside the square that would take it: the
        // press is for the editor, which has nothing there, and takes the annotation off.
        controller.pointerDown(at: CGPoint(x: 303, y: 203))
        #expect(!controller.isAdjusting)
        controller.pointerDragged(to: CGPoint(x: 330, y: 230))
        controller.pointerUp(at: CGPoint(x: 330, y: 230))

        #expect(controller.region == before)
        #expect(controller.state.selectedAnnotation == nil)
        #expect(controller.layout.showsFrameMarks)
    }

    @Test("the mouse over a corner does not mark it while an annotation is the active box")
    func noHoverOnTheMarks() {
        let controller = make()
        drawRectangle(in: controller)

        controller.pointerMoved(to: CGPoint(x: 292, y: 192))

        #expect(controller.layout.activeMark == nil)
    }

    @Test(
        "the select tool that takes hold of nothing carries the selection, unless one was taken off"
    )
    func blankPressCarries() {
        let controller = make()
        drawRectangle(in: controller)
        selectWithTheSelectTool(controller)

        // The press on a blank place only takes the annotation off.
        controller.pointerDown(at: CGPoint(x: 650, y: 450))
        #expect(!controller.isAdjusting)
        controller.pointerUp(at: CGPoint(x: 650, y: 450))
        #expect(controller.state.selectedAnnotation == nil)

        // The next one carries.
        controller.pointerDown(at: CGPoint(x: 650, y: 450))
        #expect(controller.isAdjusting)
        controller.escape()
    }

    @Test("⌥ carries the selection when nothing is selected, and is the tool's when something is")
    func optionCarries() {
        let controller = make()
        controller.pointerDown(at: CGPoint(x: 500, y: 350), option: true)
        #expect(controller.isAdjusting)
        controller.escape()

        drawRectangle(in: controller)
        controller.pointerDown(at: CGPoint(x: 650, y: 450), option: true)
        #expect(!controller.isAdjusting)
    }

    @Test("a press on the dark takes the annotation off, and does nothing when none is selected")
    func pressOnTheDark() {
        let controller = make()
        controller.pointerDown(at: CGPoint(x: 100, y: 100))
        controller.pointerUp(at: CGPoint(x: 100, y: 100))
        #expect(controller.state.annotations.isEmpty)
        #expect(controller.region == selection)

        drawRectangle(in: controller)
        controller.pointerDown(at: CGPoint(x: 100, y: 100))
        controller.pointerUp(at: CGPoint(x: 100, y: 100))

        #expect(controller.state.selectedAnnotation == nil)
        #expect(controller.state.annotations.count == 1)
        #expect(controller.region == selection)
        #expect(controller.layout.showsFrameMarks)
    }

    @Test("the handles of an annotation are taken wherever they are, outside the selection too")
    func handlesOutsideTheSelection() throws {
        let controller = make()
        let corner = try handleOutsideTheSelection(of: controller)

        controller.pointerDown(at: corner)

        // The corner of the annotation is taken: not the corner of the selection that is there.
        #expect(!controller.isAdjusting)
        #expect(controller.isDragging)
        controller.pointerUp(at: corner)
        #expect(controller.region == selection)
    }

    @Test("the layout says which handle of the annotation the mouse is on")
    func annotationHandleHover() throws {
        let controller = make()
        drawRectangle(in: controller)
        let drawn = try #require(controller.state.selectedAnnotation)
        let chrome = ObjectChrome(of: drawn, unit: 1)
        let corner = try #require(chrome.handles.first { $0.handle == .bottomRight }).center

        controller.pointerMoved(to: corner)

        #expect(controller.layout.object?.activeHandle == .bottomRight)
        #expect(controller.layout.object?.isPressed == false)
        controller.pointerDown(at: corner)
        #expect(controller.layout.object?.isPressed == true)
        controller.escape()
    }

    @Test("what an annotation does to the layout is told at once, and not in the next turn")
    func annotationChangesAreTold() {
        let controller = make(tool: .rectangle)
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        controller.pointerDown(at: CGPoint(x: 400, y: 300))
        let afterPress = told
        controller.pointerDragged(to: CGPoint(x: 450, y: 340))
        #expect(told > afterPress)
        #expect(!controller.layout.showsFrameMarks)
    }

    // MARK: The cursor

    @Test("the cursor on a corner or an edge of the selection is the one of that handle")
    func cursorOnTheMarks() {
        let controller = make()

        #expect(
            controller.cursor(at: CGPoint(x: 292, y: 192))
                == EditorCursor.cursor(for: .topLeft))
        #expect(
            controller.cursor(at: CGPoint(x: 705, y: 350)) == EditorCursor.cursor(for: .right))
        #expect(controller.cursor(at: CGPoint(x: 500, y: 195)) == EditorCursor.cursor(for: .top))
    }

    @Test(
        "the cursor over the dark is the arrow, and over a place of the selection it is the tool's")
    func cursorElsewhere() {
        let controller = make()

        #expect(controller.cursor(at: CGPoint(x: 100, y: 100)) == .arrow)
        #expect(controller.cursor(at: CGPoint(x: 500, y: 350)) == .crosshair)
    }

    @Test("the select tool over an annotation shows the four arrows, and over nothing the hand")
    func selectToolCursor() {
        let controller = make()
        drawRectangle(in: controller)
        controller.state.escape()
        controller.state.selectTool(.select)

        // On the line of the rectangle, which is not selected now.
        #expect(controller.cursor(at: CGPoint(x: 400, y: 340)) == .move)
        #expect(controller.cursor(at: CGPoint(x: 600, y: 450)) == .openHand)
    }

    @Test(
        "with an annotation selected the select tool over nothing is the arrow: a press takes it off"
    )
    func selectToolCursorWithASelection() {
        let controller = make()
        drawRectangle(in: controller)
        selectWithTheSelectTool(controller)

        #expect(controller.cursor(at: CGPoint(x: 650, y: 450)) == .arrow)
        // And the corners of the selection show nothing, as they take nothing.
        #expect(controller.cursor(at: CGPoint(x: 303, y: 203)) == .arrow)
    }

    @Test("⌥ over the selection is the open hand, when nothing is selected")
    func optionCursor() {
        let controller = make()

        #expect(controller.cursor(at: CGPoint(x: 500, y: 350), option: true) == .openHand)

        drawRectangle(in: controller)
        #expect(controller.cursor(at: CGPoint(x: 650, y: 450), option: true) != .openHand)
    }

    @Test("a handle of the annotation outside the selection has the cursor of the handle")
    func cursorOnAnAnnotationHandleOutside() throws {
        let controller = make()
        let corner = try handleOutsideTheSelection(of: controller)

        #expect(controller.cursor(at: corner) == EditorCursor.cursor(for: .topLeft))
    }

    // MARK: The arrow keys

    @Test("an arrow key moves the selection by a point, with ⇧ by ten, when nothing is selected")
    func nudgingTheSelection() {
        let controller = make()

        #expect(controller.handle(key(left)))
        #expect(controller.region == CGRect(x: 299, y: 200, width: 400, height: 300))
        #expect(controller.handle(key(down, [.shift])))
        #expect(controller.region == CGRect(x: 299, y: 210, width: 400, height: 300))
        #expect(controller.handle(key(right)))
        #expect(controller.handle(key(up)))
        #expect(controller.region == selection.offsetBy(dx: 0, dy: 9))
    }

    @Test("the selection is held inside the picture by the arrow keys")
    func nudgingIsHeldInside() {
        let controller = make(region: CGRect(x: 0, y: 0, width: 400, height: 300))

        #expect(controller.handle(key(left, [.shift])))
        #expect(controller.handle(key(up, [.shift])))

        #expect(controller.region == CGRect(x: 0, y: 0, width: 400, height: 300))
    }

    @Test("with an annotation selected the arrow keys move it, and not the selection")
    func nudgingTheAnnotation() throws {
        let controller = make()
        drawRectangle(in: controller)
        let before = try #require(controller.state.selectedAnnotation)

        #expect(controller.handle(key(right)))

        #expect(controller.region == selection)
        let after = try #require(controller.state.selectedAnnotation)
        #expect(after.start.x == before.start.x + 1)
    }

    @Test("an arrow key is the text's while one is typed, and nobody's while the mouse is down")
    func nudgingLeftAlone() {
        let typing = make(tool: .text)
        typing.pointerDown(at: CGPoint(x: 400, y: 300))
        #expect(typing.state.isEditingText)
        #expect(!typing.handle(key(left)))
        #expect(typing.region == selection)

        let dragging = make()
        dragging.pointerDown(at: CGPoint(x: 700, y: 500))
        #expect(dragging.isAdjusting)
        #expect(!dragging.handle(key(left)))
        #expect(dragging.region == selection)
        dragging.escape()
    }

    @Test("an arrow key with ⌘ is not a nudge")
    func commandArrow() {
        let controller = make()

        _ = controller.handle(key(left, [.command]))

        #expect(controller.region == selection)
    }

    @Test(
        "a selection that is moved by a key is told to the views, and keeps its size on the pixels")
    func nudgingIsTold() {
        let controller = make()
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        _ = controller.handle(key(left))

        #expect(told == 1)
        #expect(controller.layout.region == controller.region)
    }

    // MARK: What the picture shows

    @Test("the picture shows the size of the selection while it has its marks, and not after")
    func sceneLabel() {
        let controller = make()
        let shown = controller.layout.scene(height: 700)
        #expect(shown.highlight?.label == .size(selection.size))
        #expect(shown.highlight?.rect == CGRect(x: 300, y: 200, width: 400, height: 300))

        drawRectangle(in: controller)
        #expect(controller.layout.scene(height: 700).highlight?.label == nil)
    }

    // MARK: The bend of an arrow (M11.11)

    @Test("bending an arrow is not kept inside the selection; dragging its end still is")
    func bendLeavesTheSelection() throws {
        let controller = make()
        // An arrow across the middle of the selection, which is (300, 200) to (700, 500).
        controller.pointerDown(at: CGPoint(x: 350, y: 300))
        controller.pointerDragged(to: CGPoint(x: 500, y: 300))
        controller.pointerUp(at: CGPoint(x: 650, y: 300))
        let drawn = try #require(controller.state.annotations.last)
        #expect(drawn.kind == .arrow)

        // The middle handle is at (500, 300); the mouse goes to 700, below the selection.
        controller.pointerDown(at: CGPoint(x: 500, y: 300))
        #expect(controller.state.isBending)
        controller.pointerDragged(to: CGPoint(x: 500, y: 700))
        controller.pointerUp(at: CGPoint(x: 500, y: 700))
        let bent = try #require(controller.state.annotations.last)
        #expect(bent.bend == CGPoint(x: 500, y: 700))

        // The end is still kept inside the selection: 700 is past its bottom of 500.
        controller.pointerDown(at: CGPoint(x: 650, y: 300))
        controller.pointerDragged(to: CGPoint(x: 650, y: 700))
        controller.pointerUp(at: CGPoint(x: 650, y: 700))
        let ended = try #require(controller.state.annotations.last)
        #expect(ended.end.y == 500)
    }
}
