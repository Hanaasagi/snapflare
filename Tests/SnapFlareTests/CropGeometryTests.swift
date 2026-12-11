import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("CropGeometry")
struct CropGeometryTests {
    private let picture = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    private func selection(from anchor: CGPoint, to mouse: CGPoint, in area: CGRect? = nil)
        -> CGRect?
    {
        CropGeometry.selection(from: anchor, to: mouse, within: area ?? picture)
    }

    // MARK: A new selection

    @Test("a drag makes the rectangle between the press and the mouse, whichever way it goes")
    func fourDirections() {
        for (from, to) in [
            (point(110, 60), point(10, 10)), (point(10, 10), point(110, 60)),
            (point(110, 10), point(10, 60)), (point(10, 60), point(110, 10)),
        ] {
            #expect(selection(from: from, to: to) == rect(10, 10, 100, 50))
        }
    }

    @Test("a drag that does not go 3 points either way is a click and makes nothing")
    func clicks() {
        #expect(selection(from: point(10, 10), to: point(10, 10)) == nil)
        #expect(selection(from: point(10, 10), to: point(12, 12)) == nil)
        #expect(selection(from: point(10, 10), to: point(11, 12.9)) == nil)
        // 3 points along one side is a drag, and it makes the smallest selection.
        #expect(selection(from: point(10, 10), to: point(13, 10)) == rect(10, 10, 8, 8))
        #expect(selection(from: point(10, 10), to: point(10, 7)) == rect(10, 2, 8, 8))
    }

    @Test("the selection stays in the picture, and a press in the margin starts at the edge")
    func insideThePicture() {
        #expect(selection(from: point(-20, 30), to: point(500, 400)) == rect(0, 30, 200, 70))
        #expect(selection(from: point(-5, -5), to: point(30, 40)) == rect(0, 0, 30, 40))
        // Measured after it is kept in: 5 points to the edge is a drag, and the side that is too
        // short for 8 goes the other way, as the edge leaves no room for it.
        #expect(selection(from: point(195, 50), to: point(900, 52)) == rect(187, 50, 8, 8))
    }

    @Test("no side is shorter than 8 points, on the side the mouse is on")
    func minimumSide() {
        #expect(selection(from: point(50, 50), to: point(53, 80)) == rect(50, 50, 8, 30))
        #expect(selection(from: point(50, 50), to: point(47, 20)) == rect(42, 20, 8, 30))
        #expect(selection(from: point(50, 50), to: point(80, 52)) == rect(50, 50, 30, 8))
        #expect(selection(from: point(50, 50), to: point(80, 48)) == rect(50, 42, 30, 8))
    }

    @Test("at the edge of the picture the short side goes the other way")
    func minimumSideAtTheEdge() {
        #expect(selection(from: point(195, 50), to: point(199, 20)) == rect(187, 20, 8, 30))
        #expect(selection(from: point(5, 50), to: point(1, 80)) == rect(5, 50, 8, 30))
        #expect(selection(from: point(50, 97), to: point(80, 99)) == rect(50, 89, 30, 8))
    }

    @Test("a picture that is shorter than 8 points gives a selection that stays in it")
    func shortPicture() {
        let thin = rect(0, 0, 200, 5)
        let made = selection(from: point(20, 1), to: point(90, 4), in: thin)
        #expect(made?.minX == 20)
        #expect(made?.maxX == 90)
        #expect((made?.height ?? 0) > 0)
        #expect(thin.contains(made ?? .zero))
    }

    @Test("a picture that does not start at 0 is the area, not the origin")
    func croppedPicture() {
        let cropped = rect(100, 50, 300, 200)
        #expect(
            selection(from: point(90, 40), to: point(150, 120), in: cropped)
                == rect(100, 50, 50, 70))
        #expect(
            selection(from: point(390, 240), to: point(900, 900), in: cropped)
                == rect(390, 240, 10, 10))
    }

    // MARK: Moving

    @Test("moving keeps the size, and stops at the edge of the picture")
    func moving() {
        let box = rect(50, 20, 60, 40)
        #expect(
            CropGeometry.moved(box, by: CGSize(width: 10, height: -5), within: picture)
                == rect(60, 15, 60, 40))
        #expect(
            CropGeometry.moved(box, by: CGSize(width: 500, height: 500), within: picture)
                == rect(140, 60, 60, 40))
        #expect(
            CropGeometry.moved(box, by: CGSize(width: -500, height: -500), within: picture)
                == rect(0, 0, 60, 40))
    }

    @Test("moving inside a picture that does not start at 0")
    func movingInACroppedPicture() {
        let cropped = rect(100, 50, 300, 200)
        let box = rect(150, 100, 60, 40)
        #expect(
            CropGeometry.moved(box, by: CGSize(width: -500, height: -500), within: cropped)
                == rect(100, 50, 60, 40))
        #expect(
            CropGeometry.moved(box, by: CGSize(width: 500, height: 500), within: cropped)
                == rect(340, 210, 60, 40))
    }

    @Test("a selection as large as the picture does not move")
    func movingTheWholePicture() {
        #expect(
            CropGeometry.moved(picture, by: CGSize(width: 30, height: -30), within: picture)
                == picture)
    }

    // MARK: Changing the size

    private func resized(_ box: CGRect, _ handle: AnnotationHandle, to mouse: CGPoint) -> CGRect {
        CropGeometry.resized(box, handle, to: mouse, within: picture)
    }

    @Test("a corner takes two edges and the opposite corner stays")
    func corners() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .topLeft, to: point(30, 10)) == rect(30, 10, 80, 50))
        #expect(resized(box, .topRight, to: point(150, 30)) == rect(50, 30, 100, 30))
        #expect(resized(box, .bottomRight, to: point(120, 90)) == rect(50, 20, 70, 70))
        #expect(resized(box, .bottomLeft, to: point(60, 70)) == rect(60, 20, 50, 50))
    }

    @Test("the middle of an edge takes that edge and nothing else")
    func edges() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .top, to: point(999, 5)) == rect(50, 5, 60, 55))
        #expect(resized(box, .bottom, to: point(-9, 90)) == rect(50, 20, 60, 70))
        #expect(resized(box, .left, to: point(20, 999)) == rect(20, 20, 90, 40))
        #expect(resized(box, .right, to: point(180, -9)) == rect(50, 20, 130, 40))
    }

    @Test("taken past the opposite edge, the selection turns over")
    func turnsOver() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .right, to: point(20, 30)) == rect(20, 20, 30, 40))
        #expect(resized(box, .left, to: point(150, 30)) == rect(110, 20, 40, 40))
        #expect(resized(box, .bottom, to: point(80, 5)) == rect(50, 5, 60, 15))
        #expect(resized(box, .topLeft, to: point(130, 90)) == rect(110, 60, 20, 30))
    }

    @Test("no side gets shorter than 8 points and the edge that is not moved stays")
    func shortest() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .right, to: point(52, 30)) == rect(50, 20, 8, 40))
        #expect(resized(box, .left, to: point(108, 30)) == rect(102, 20, 8, 40))
        #expect(resized(box, .bottom, to: point(80, 22)) == rect(50, 20, 60, 8))
        #expect(resized(box, .top, to: point(80, 58)) == rect(50, 52, 60, 8))
    }

    @Test("it does not leave the picture")
    func resizingInside() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .bottomRight, to: point(900, 900)) == rect(50, 20, 150, 80))
        #expect(resized(box, .topLeft, to: point(-900, -900)) == rect(0, 0, 110, 60))
    }

    @Test("the ends of an arrow are no handles of a selection")
    func wrongHandles() {
        let box = rect(50, 20, 60, 40)
        #expect(resized(box, .start, to: point(10, 10)) == box)
        #expect(resized(box, .end, to: point(10, 10)) == box)
    }

    // MARK: Handles

    @Test("the eight handles are the corners and the middles of the edges")
    func handlePositions() {
        let box = rect(10, 20, 100, 60)
        let spots = Dictionary(
            uniqueKeysWithValues: CropGeometry.handlePositions(of: box).map {
                ($0.handle, $0.position)
            })
        #expect(spots.count == 8)
        #expect(spots[.topLeft] == point(10, 20))
        #expect(spots[.topRight] == point(110, 20))
        #expect(spots[.bottomRight] == point(110, 80))
        #expect(spots[.bottomLeft] == point(10, 80))
        #expect(spots[.top] == point(60, 20))
        #expect(spots[.right] == point(110, 50))
        #expect(spots[.bottom] == point(60, 80))
        #expect(spots[.left] == point(10, 50))
    }

    @Test("the handle within the reach is taken, and it is the nearest one")
    func handleHit() {
        let box = rect(10, 20, 100, 60)
        #expect(CropGeometry.handle(at: point(12, 22), of: box, radius: 7) == .topLeft)
        #expect(CropGeometry.handle(at: point(60, 25), of: box, radius: 7) == .top)
        #expect(CropGeometry.handle(at: point(105, 50), of: box, radius: 7) == .right)
        #expect(CropGeometry.handle(at: point(110, 87), of: box, radius: 7) == .bottomRight)
        // Just outside the reach, and in the middle of the selection.
        #expect(CropGeometry.handle(at: point(60, 28.1), of: box, radius: 7) == nil)
        #expect(CropGeometry.handle(at: point(60, 50), of: box, radius: 7) == nil)
    }

    @Test("on a very small selection, the corner wins over the middle when both are as near")
    func handlesCloseTogether() {
        let tiny = rect(0, 0, 8, 8)
        #expect(CropGeometry.handle(at: point(2, 0), of: tiny, radius: 7) == .topLeft)
        #expect(CropGeometry.handle(at: point(6, 0), of: tiny, radius: 7) == .topRight)
        #expect(CropGeometry.handle(at: point(3, 0), of: tiny, radius: 7) == .top)
    }

    // MARK: Pixels

    @Test("the edges go to the nearest pixel line")
    func alignedToPixels() {
        let made = CropGeometry.aligned(rect(10.2, 20.6, 50.4, 30.1), scale: 1, within: picture)
        #expect(made == rect(10, 21, 51, 30))
        // On a display with two pixels to a point, the lines are half a point apart.
        let retina = CropGeometry.aligned(
            rect(10.2, 20.6, 50.4, 30.1), scale: 2, within: rect(0, 0, 200, 100))
        #expect(retina == rect(10, 20.5, 50.5, 30))
    }

    @Test("a selection that is on the pixels already stays as it is")
    func alignedStays() {
        let box = rect(10, 20.5, 50.5, 30)
        #expect(CropGeometry.aligned(box, scale: 2, within: picture) == box)
        #expect(CropGeometry.aligned(picture, scale: 2, within: picture) == picture)
    }

    @Test("it stays in the picture and is at least a pixel wide and high")
    func alignedInside() {
        let outside = CropGeometry.aligned(rect(-4.4, -4.4, 300, 300), scale: 1, within: picture)
        #expect(outside == picture)
        let thin = CropGeometry.aligned(rect(10.4, 20.4, 0.1, 0.2), scale: 1, within: picture)
        #expect(thin == rect(10, 20, 1, 1))
        let corner = CropGeometry.aligned(rect(199.9, 99.9, 0.05, 0.05), scale: 1, within: picture)
        #expect(corner == rect(199, 99, 1, 1))
        // Both edges are nearest to the same line, and it is a pixel wide all the same.
        let between = CropGeometry.aligned(rect(10.1, 20.1, 0.1, 0.1), scale: 1, within: picture)
        #expect(between == rect(10, 20, 1, 1))
    }

    @Test("a picture that does not start at 0 keeps its own grid")
    func alignedInACroppedPicture() {
        let cropped = rect(100, 50.5, 300, 200)
        let made = CropGeometry.aligned(rect(90, 40, 600, 600), scale: 2, within: cropped)
        #expect(made == cropped)
    }

    @Test("the pixels a rectangle covers")
    func pixels() {
        #expect(
            CropGeometry.pixels(of: rect(10, 20.5, 50.5, 30), scale: 2) == rect(20, 41, 101, 60))
        #expect(CropGeometry.pixels(of: rect(10, 20, 50, 30), scale: 1) == rect(10, 20, 50, 30))
        #expect(CropGeometry.pixels(of: picture, scale: 3) == rect(0, 0, 600, 300))
        // A rectangle that is not on the lines goes to the nearest one at each of its edges.
        #expect(
            CropGeometry.pixels(of: rect(10.4, 20.4, 50.2, 30.4), scale: 1) == rect(10, 20, 51, 31))
        #expect(
            CropGeometry.pixels(of: rect(10.6, 20.6, 50.2, 30.4), scale: 1) == rect(11, 21, 50, 30))
    }

    // MARK: The buttons

    private let buttons = CGSize(width: 62, height: 28)
    private let visible = CGRect(x: 0, y: 0, width: 800, height: 600)

    private func place(_ box: CGRect, in area: CGRect? = nil) -> CGRect {
        CropGeometry.buttonFrame(under: box, size: buttons, within: area ?? visible)
    }

    @Test("the buttons are under the selection, in the middle, 8 points away")
    func below() {
        #expect(place(rect(200, 100, 200, 100)) == rect(269, 208, 62, 28))
    }

    @Test("with no room under the selection they go above it")
    func above() {
        // Under it there would be 600 − 8 − 28 = 564 at most for the top of the buttons.
        #expect(place(rect(200, 480, 200, 100)) == rect(269, 444, 62, 28))
        // Exactly enough room under it is still under.
        #expect(place(rect(200, 300, 200, 256)) == rect(269, 564, 62, 28))
        #expect(place(rect(200, 300, 200, 257)).minY < 300)
    }

    @Test("with no room above or under they are inside, near the bottom")
    func inside() {
        #expect(place(rect(20, 20, 760, 560)) == rect(369, 542, 62, 28))
    }

    @Test("the buttons stay in the visible area, 8 points from its edges")
    func clamped() {
        #expect(place(rect(0, 100, 20, 50)).minX == 8)
        #expect(place(rect(780, 100, 20, 50)).maxX == 792)
        // A selection that has been scrolled up out of sight: they stay at the top.
        #expect(place(rect(200, -300, 200, 100)).minY == 8)
    }

    @Test("a visible area that is not at the origin moves the buttons with it")
    func visibleAreaOffset() {
        let area = CGRect(x: 100, y: 50, width: 400, height: 300)
        #expect(place(rect(150, 80, 100, 60), in: area) == rect(169, 148, 62, 28))
        #expect(place(rect(100, 80, 20, 60), in: area).minX == 108)
    }

    @Test("an area smaller than the buttons puts them at its top left margin")
    func tinyArea() {
        let area = CGRect(x: 0, y: 0, width: 50, height: 20)
        #expect(place(rect(5, 5, 30, 8), in: area) == rect(8, 8, 62, 28))
    }
}
