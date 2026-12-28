import CoreGraphics
import Testing

@testable import SnapFlare

/// The editing in place of the picture of a window (M10.6, F-014, ADR-044): the picture is the
/// window and nothing else, shown on a display where it is put, as large as it is or smaller. The
/// selection is a part of it, and so are the annotations: they are in the points of the picture,
/// wherever it is shown, while the mouse, the bar and the card are in the points of the display.
@MainActor
@Suite("QuickEditController, the picture of a window")
struct QuickEditWindowPictureTests {
    /// A display of 1000 × 700 points, with the origin of its own.
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    /// The picture of a window of 600 × 400 points: 1200 × 800 pixels.
    private let whole = CGRect(x: 0, y: 0, width: 600, height: 400)
    /// Where it is shown on the display at its own size, and at half of it.
    private let shownWhole = CGRect(x: 100, y: 120, width: 600, height: 400)
    private let shownHalf = CGRect(x: 100, y: 120, width: 300, height: 200)

    private func make(
        shown: CGRect? = nil, region: CGRect? = nil, scale: CGFloat = 2,
        displayScale: CGFloat? = nil
    ) -> QuickEditController {
        QuickEditController(
            display: display,
            shot: Shot(
                image: TestImages.redBlue(width: Int(600 * scale), height: Int(400 * scale)),
                scale: scale),
            region: region ?? whole, visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, pictureFrame: shown ?? shownWhole, displayScale: displayScale,
            scheduler: ManualScheduler())
    }

    private func result(of controller: QuickEditController) -> QuickEditResultBox {
        let box = QuickEditResultBox()
        controller.onFinish = { box.results.append($0) }
        return box
    }

    /// A drag with a press at `from`, a move to `to`, and the release there; points of the display.
    private func drag(
        _ controller: QuickEditController, from: CGPoint, to: CGPoint, option: Bool = false
    ) {
        controller.pointerDown(at: from, option: option)
        controller.pointerDragged(to: to)
        controller.pointerUp(at: to)
    }

    // MARK: The picture

    @Test("the picture is the window, shown where it is put, and the selection is all of it")
    func start() {
        let controller = make()

        #expect(controller.showsWindowPicture)
        #expect(controller.pictureFrame == shownWhole)
        #expect(controller.zoom == 1)
        #expect(controller.region == whole)
        #expect(controller.state.imageSize == CGSize(width: 600, height: 400))
        #expect(controller.state.zoom.scale == 1)
        #expect(controller.layout.region == shownWhole)
        #expect(controller.layout.pictureRegion == whole)
    }

    @Test("the picture of a display is the display, and has no place of its own")
    func displayPicture() {
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: CGRect(x: 300, y: 200, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            scheduler: ManualScheduler())

        #expect(!controller.showsWindowPicture)
        #expect(controller.pictureFrame == CGRect(x: 0, y: 0, width: 1000, height: 700))
        #expect(controller.zoom == 1)
        #expect(controller.displayScale == 2)
        #expect(controller.layout.region == controller.layout.pictureRegion)
    }

    @Test("a picture that is shown smaller is edited at the scale that it is shown at")
    func zoomedPicture() {
        let controller = make(shown: shownHalf)

        #expect(controller.zoom == 0.5)
        #expect(controller.state.zoom.scale == 0.5)
        #expect(controller.state.imageSize == CGSize(width: 600, height: 400))
        #expect(controller.layout.region == shownHalf)
    }

    @Test("the selection is shown where the picture is, and counted in the points of the picture")
    func selectionOnTheDisplay() {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))

        #expect(controller.region == CGRect(x: 200, y: 100, width: 200, height: 150))
        #expect(controller.layout.region == CGRect(x: 200, y: 170, width: 100, height: 75))
        #expect(controller.layout.pictureRegion == CGRect(x: 200, y: 100, width: 200, height: 150))
    }

    @Test("the selection is on the pixels of the picture, not those of the display")
    func onThePixelsOfThePicture() {
        // A picture of one pixel to the point, on a display of two: whole points, not halves.
        let controller = make(
            region: CGRect(x: 200.3, y: 100.2, width: 200.4, height: 150.1), scale: 1,
            displayScale: 2)

        #expect(controller.displayScale == 2)
        #expect(controller.region == CGRect(x: 200, y: 100, width: 201, height: 150))
    }

    // MARK: The selection stays in the picture

    @Test(
        "no handle takes the selection out of the picture, however far the mouse goes",
        arguments: [
            (
                AnnotationHandle.topLeft, CGPoint(x: -5000, y: -5000),
                CGRect(x: 0, y: 0, width: 400, height: 250)
            ),
            (.top, CGPoint(x: 400, y: -5000), CGRect(x: 200, y: 0, width: 200, height: 250)),
            (.topRight, CGPoint(x: 5000, y: -5000), CGRect(x: 200, y: 0, width: 400, height: 250)),
            (.right, CGPoint(x: 5000, y: 295), CGRect(x: 200, y: 100, width: 400, height: 150)),
            (
                .bottomRight, CGPoint(x: 5000, y: 5000),
                CGRect(x: 200, y: 100, width: 400, height: 300)
            ),
            (.bottom, CGPoint(x: 400, y: 5000), CGRect(x: 200, y: 100, width: 200, height: 300)),
            (
                .bottomLeft, CGPoint(x: -5000, y: 5000),
                CGRect(x: 0, y: 100, width: 400, height: 300)
            ),
            (.left, CGPoint(x: -5000, y: 295), CGRect(x: 0, y: 100, width: 400, height: 150)),
        ])
    func handlesStopAtThePicture(handle: AnnotationHandle, to: CGPoint, expected: CGRect) {
        // The selection is (200, 100, 200, 150) of the picture, which is shown at (100, 120).
        let controller = make(region: CGRect(x: 200, y: 100, width: 200, height: 150))
        let grip = AnnotationHandle.positions(ofBox: controller.layout.region)
            .first { $0.handle == handle }!.position

        drag(controller, from: grip, to: to)

        #expect(controller.region == expected)
        // The display is much larger than the picture: it is the picture that holds it.
        #expect(controller.layout.region == expected.offsetBy(dx: 100, dy: 120))
    }

    @Test("a picture that is larger than the display is held by the picture, not by the display")
    func pictureLargerThanTheDisplay() {
        // 1400 × 1000 points shown at 60%, which is 840 × 600 on a display of 1000 × 700: the
        // selection is larger than the display is, and is in the picture.
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 1400, height: 1000), scale: 1),
            region: CGRect(x: 0, y: 0, width: 1400, height: 1000),
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            pictureFrame: CGRect(x: 80, y: 50, width: 840, height: 600),
            scheduler: ManualScheduler())
        #expect(controller.region == CGRect(x: 0, y: 0, width: 1400, height: 1000))

        // The top left handle in by 10 points of the screen, which are about 17 of the picture.
        drag(controller, from: CGPoint(x: 80, y: 50), to: CGPoint(x: 90, y: 60))

        #expect(controller.region.maxX == 1400)
        #expect(controller.region.maxY == 1000)
        #expect(controller.region.width > 1300)
        #expect(controller.region.height > 900)
    }

    @Test("a handle can be dragged as far as the picture goes, which is farther than the display")
    func handleBeyondTheDisplay() {
        // The same picture, shown at 60%, with a selection that is half of it.
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 1400, height: 1000), scale: 1),
            region: CGRect(x: 0, y: 0, width: 700, height: 500),
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            pictureFrame: CGRect(x: 80, y: 50, width: 840, height: 600),
            scheduler: ManualScheduler())

        // The bottom right handle from (500, 350) to (900, 600) on the display, which are
        // about 1367 and 917 of the picture: past the 1000 and 700 points of the display.
        drag(controller, from: CGPoint(x: 500, y: 350), to: CGPoint(x: 900, y: 600))

        #expect(controller.region.minX == 0)
        #expect(controller.region.minY == 0)
        #expect(controller.region.maxX > 1300)
        #expect(controller.region.maxY > 900)
    }

    @Test("a selection that is carried stops at the edges of the picture, and keeps its size")
    func carryingStopsAtThePicture() {
        let controller = make(region: CGRect(x: 200, y: 100, width: 200, height: 150))

        // ⌥ carries it, from inside, by 10000 points in each direction.
        drag(
            controller, from: CGPoint(x: 400, y: 300), to: CGPoint(x: 10400, y: 10300), option: true
        )
        #expect(controller.region == CGRect(x: 400, y: 250, width: 200, height: 150))

        drag(
            controller, from: CGPoint(x: 600, y: 450), to: CGPoint(x: -9400, y: -9550),
            option: true)
        #expect(controller.region == CGRect(x: 0, y: 0, width: 200, height: 150))
    }

    @Test("a selection that is carried goes as far as the mouse does, on the screen")
    func carryingAtAScale() {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 100, y: 100, width: 200, height: 100))

        // 20 points of the screen are 40 of the picture.
        drag(controller, from: CGPoint(x: 200, y: 200), to: CGPoint(x: 220, y: 210), option: true)

        #expect(controller.region == CGRect(x: 140, y: 120, width: 200, height: 100))
        #expect(controller.layout.region == CGRect(x: 170, y: 180, width: 100, height: 50))
    }

    @Test("a handle is pulled as far as the mouse goes, on the screen, at the scale of the picture")
    func resizingAtAScale() {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))
        // The right edge of the selection is at 300 on the screen, in the middle at 207.5.
        let grip = CGPoint(x: 300, y: 207.5)

        drag(controller, from: grip, to: CGPoint(x: 320, y: 207.5))

        #expect(controller.region == CGRect(x: 200, y: 100, width: 240, height: 150))
    }

    @Test("a handle is taken hold of from as far as it reaches on the screen, not in the picture")
    func reachIsOnTheScreen() {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))

        // 9 points of the screen outside the middle of the right edge, which is 18 of the
        // picture; the band of an edge reaches 10 points of the screen outside it.
        controller.pointerDown(at: CGPoint(x: 309, y: 207.5))
        #expect(controller.isAdjusting)
        controller.escape()

        // 11 is out of reach; it is outside the selection, where nothing is.
        controller.pointerDown(at: CGPoint(x: 311, y: 207.5))
        #expect(!controller.isAdjusting)
    }

    @Test("a press on the display, but not on the picture, is nothing")
    func outsideThePicture() {
        let controller = make(region: CGRect(x: 200, y: 100, width: 200, height: 150))
        let before = controller.state.annotations

        // Over the display, to the left and above the picture.
        drag(controller, from: CGPoint(x: 40, y: 60), to: CGPoint(x: 90, y: 100))

        #expect(controller.region == CGRect(x: 200, y: 100, width: 200, height: 150))
        #expect(controller.state.annotations == before)
        #expect(!controller.isAdjusting)
    }

    // MARK: The annotations

    @Test("an annotation is in the points of the picture, wherever it is shown, and at any scale")
    func annotationsInThePicture() throws {
        let atSize = make()
        // The arrow tool; a drag from (150, 200) to (350, 300) on the display is a drag from
        // (50, 80) to (250, 180) on the picture, which is shown at (100, 120).
        drag(atSize, from: CGPoint(x: 150, y: 200), to: CGPoint(x: 350, y: 300))
        let first = try #require(atSize.state.annotations.first)
        #expect(first.start == CGPoint(x: 50, y: 80))
        #expect(first.end == CGPoint(x: 250, y: 180))

        let halved = make(shown: shownHalf)
        // The same two points of the display are twice as far apart on the picture.
        drag(halved, from: CGPoint(x: 150, y: 170), to: CGPoint(x: 250, y: 220))
        let second = try #require(halved.state.annotations.first)
        #expect(second.start == CGPoint(x: 100, y: 100))
        #expect(second.end == CGPoint(x: 300, y: 200))
    }

    @Test("what is being drawn follows the mouse, on the picture, before the mouse is let go")
    func draftFollowsTheMouse() throws {
        let controller = make(shown: shownHalf)

        controller.pointerDown(at: CGPoint(x: 150, y: 170))
        controller.pointerDragged(to: CGPoint(x: 250, y: 220))

        let draft = try #require(controller.state.draft)
        #expect(draft.start == CGPoint(x: 100, y: 100))
        #expect(draft.end == CGPoint(x: 300, y: 200))
        controller.pointerUp(at: CGPoint(x: 250, y: 220))
    }

    @Test("a drawing is held in the selection, at the scale of the picture")
    func drawingStaysInTheSelection() throws {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))

        // Starts inside the selection (150 + 100 …) and ends far outside the picture.
        drag(controller, from: CGPoint(x: 230, y: 190), to: CGPoint(x: 900, y: 900))

        let arrow = try #require(controller.state.annotations.first)
        #expect(arrow.start == CGPoint(x: 260, y: 140))
        #expect(arrow.end == CGPoint(x: 400, y: 250))
    }

    // MARK: The bar, the cursor, and the end

    @Test("the bar is under the selection as it is on the screen, whatever the scale")
    func barIsUnderTheSelectionOnTheScreen() throws {
        let atSize = make()
        atSize.setBarSize(CGSize(width: 480, height: 40))
        let halved = make(shown: shownHalf)
        halved.setBarSize(CGSize(width: 480, height: 40))

        // Under the picture, 12 away, with its right edge on that of the selection.
        let sized = try #require(atSize.layout.bar)
        #expect(sized == CGRect(x: 220, y: 532, width: 480, height: 40))
        // The bar is wider than the selection is: it is held 8 inside the display.
        let small = try #require(halved.layout.bar)
        #expect(small == CGRect(x: 8, y: 332, width: 480, height: 40))
    }

    @Test(
        "the cursor is the one of the handle, or of the picture, where the mouse is on the screen")
    func cursors() {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))

        // On the right edge of the selection, and on the part of the display that is not the
        // picture.
        #expect(
            controller.cursor(at: CGPoint(x: 300, y: 207.5)) == EditorCursor.cursor(for: .right))
        #expect(controller.cursor(at: CGPoint(x: 20, y: 20)) == .arrow)
    }

    @Test("the cursor over a handle of a drawing is told where the mouse is on the picture")
    func cursorOverADrawing() {
        let controller = make(shown: shownHalf)
        controller.state.selectTool(.rectangle)
        drag(controller, from: CGPoint(x: 150, y: 170), to: CGPoint(x: 250, y: 220))
        #expect(controller.state.selectedAnnotation != nil)

        // The corner of the rectangle at (300, 200) of the picture is at (250, 220) on the display.
        #expect(
            controller.cursor(at: CGPoint(x: 250, y: 220)) == EditorCursor.cursor(for: .bottomRight)
        )
    }

    @Test(
        "the select tool does not carry the selection from near a drawing, as near as on the screen"
    )
    func nearADrawingOnTheScreen() {
        let controller = make(shown: shownHalf)
        controller.state.selectTool(.rectangle)
        // The rectangle from (100, 100) to (300, 200) of the picture.
        drag(controller, from: CGPoint(x: 150, y: 170), to: CGPoint(x: 250, y: 220))
        controller.state.selectTool(.select)

        // 10 points of the picture above its top edge, which is 5 on the screen: within the
        // reach of a drawing there, 6 points of the screen, which are 12 of the picture. The
        // four arrows say that a press takes hold of the drawing, and not of the selection.
        #expect(controller.cursor(at: CGPoint(x: 175, y: 165)) == .move)
        // 40 points above it, 20 on the screen: nothing of the picture, so it carries.
        #expect(controller.cursor(at: CGPoint(x: 175, y: 150)) == .openHand)
    }

    @Test("the card is kept off the selection as it is on the screen, not as it is on the picture")
    func cardIsKeptOffTheSelectionOnTheScreen() throws {
        // A picture of 300 × 400 at the right of the display, down to its foot: the bar goes
        // above it, and the card under the bar would be on the top of the selection, which is at
        // 650 across. Counted in the points of the picture, which are 0 to 300 across, the card
        // would be clear of it.
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 600, height: 800), scale: 2),
            region: CGRect(x: 0, y: 0, width: 300, height: 400),
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            pictureFrame: CGRect(x: 650, y: 300, width: 300, height: 400),
            scheduler: ManualScheduler())
        controller.state.selectTool(.rectangle)
        controller.setBarSize(CGSize(width: 480, height: 40))
        // A tall card: the label and the gaps leave the bar 84 points above the selection.
        controller.setCardSize(CGSize(width: 300, height: 90))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])

        let layout = controller.layout
        let bar = try #require(layout.bar)
        let card = try #require(layout.card)

        #expect(bar.maxY < 300)
        #expect(card.edge == .above)
    }

    @Test("✓ gives the selection and the annotations in the points of the picture")
    func confirming() throws {
        let controller = make(
            shown: shownHalf, region: CGRect(x: 200, y: 100, width: 200, height: 150))
        let box = result(of: controller)
        drag(controller, from: CGPoint(x: 230, y: 190), to: CGPoint(x: 280, y: 210))

        controller.confirm()

        guard case .confirmed(let rect, let annotations, _)? = box.results.first else {
            Issue.record("no confirmation: \(box.results)")
            return
        }
        // Not in the global points of the display: the points of the picture, from its top left.
        #expect(rect == CGRect(x: 200, y: 100, width: 200, height: 150))
        #expect(annotations.count == 1)
    }

    @Test(
        "pinning gives the selection in the points of the picture, and where it is shown on the display",
        arguments: [
            // At its own size, from (100, 120): the selection moves by that and keeps its size.
            (
                CGRect(x: 100, y: 120, width: 600, height: 400),
                CGRect(x: 200, y: 100, width: 200, height: 150),
                CGRect(x: 300, y: 220, width: 200, height: 150)
            ),
            // At half of it: the selection is half as large on the display, and the half of its
            // distance from the corner of the picture.
            (
                CGRect(x: 100, y: 120, width: 300, height: 200),
                CGRect(x: 200, y: 100, width: 200, height: 150),
                CGRect(x: 200, y: 170, width: 100, height: 75)
            ),
        ])
    func pinning(shown: CGRect, region: CGRect, onDisplay: CGRect) throws {
        let controller = make(shown: shown, region: region)
        let box = result(of: controller)

        controller.pin()

        #expect(
            box.results == [
                .pinned(rect: region, annotations: [], shownAt: onDisplay, watermark: .standard)
            ])
    }
}
