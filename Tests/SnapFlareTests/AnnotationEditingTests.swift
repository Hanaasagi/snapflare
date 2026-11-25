import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("AnnotationEditing")
struct AnnotationEditingTests {
    private let image = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 100 × 50 at (10, 10).
    private func shape(_ kind: AnnotationKind = .rectangle) -> Annotation {
        Annotation(
            id: 3, kind: kind, start: point(10, 10), end: point(110, 60),
            style: AnnotationStyle(color: .green, width: .thick, isFilled: true))
    }

    /// From (10, 10) to (110, 10).
    private var arrow: Annotation {
        Annotation(
            id: 4, kind: .arrow, start: point(10, 10), end: point(110, 10),
            style: AnnotationStyle())
    }

    // MARK: Moving

    @Test("an annotation moves by what the mouse moved")
    func move() {
        for kind in [AnnotationKind.rectangle, .ellipse] {
            let moved = shape(kind).moved(by: CGSize(width: 50, height: 20), within: image)
            #expect(moved.start == point(60, 30))
            #expect(moved.end == point(160, 80))
        }
        let arrowMoved = arrow.moved(by: CGSize(width: -5, height: 7), within: image)
        #expect(arrowMoved.start == point(5, 17))
        #expect(arrowMoved.end == point(105, 17))
    }

    @Test("a move changes the place only, not the identity, the kind or the look")
    func moveKeepsTheRest() {
        let original = shape()
        let moved = original.moved(by: CGSize(width: 1, height: 1), within: image)
        #expect(moved.id == original.id)
        #expect(moved.kind == original.kind)
        #expect(moved.style == original.style)
    }

    @Test("an annotation stops at the edge of the image, it does not leave")
    func moveStopsAtTheEdge() {
        let right = shape().moved(by: CGSize(width: 500, height: 0), within: image)
        #expect(right.start == point(100, 10))
        #expect(right.end == point(200, 60))

        let upLeft = shape().moved(by: CGSize(width: -500, height: -500), within: image)
        #expect(upLeft.start == point(0, 0))
        #expect(upLeft.end == point(100, 50))

        let down = arrow.moved(by: CGSize(width: 0, height: 500), within: image)
        #expect(down.start == point(10, 100))
        #expect(down.end == point(110, 100))
    }

    // MARK: Resizing a rectangle or an ellipse

    @Test("a corner moves two edges")
    func corners() {
        for kind in [AnnotationKind.rectangle, .ellipse] {
            let bottomRight = shape(kind).resized(.bottomRight, to: point(150, 80), within: image)
            #expect(bottomRight.start == point(10, 10))
            #expect(bottomRight.end == point(150, 80))

            let topLeft = shape(kind).resized(.topLeft, to: point(30, 20), within: image)
            #expect(topLeft.start == point(30, 20))
            #expect(topLeft.end == point(110, 60))

            let topRight = shape(kind).resized(.topRight, to: point(150, 5), within: image)
            #expect(topRight.start == point(10, 5))
            #expect(topRight.end == point(150, 60))

            let bottomLeft = shape(kind).resized(.bottomLeft, to: point(0, 90), within: image)
            #expect(bottomLeft.start == point(0, 10))
            #expect(bottomLeft.end == point(110, 90))
        }
    }

    @Test("the middle of an edge moves that edge only, whatever the other coordinate of the mouse")
    func edges() {
        let right = shape().resized(.right, to: point(90, 99), within: image)
        #expect(right.start == point(10, 10))
        #expect(right.end == point(90, 60))

        let left = shape().resized(.left, to: point(40, 0), within: image)
        #expect(left.start == point(40, 10))
        #expect(left.end == point(110, 60))

        let top = shape().resized(.top, to: point(500, 30), within: image)
        #expect(top.start == point(10, 30))
        #expect(top.end == point(110, 60))

        let bottom = shape().resized(.bottom, to: point(-5, 90), within: image)
        #expect(bottom.start == point(10, 10))
        #expect(bottom.end == point(110, 90))
    }

    @Test("past the opposite edge the shape turns over")
    func turnsOver() {
        let flipped = shape().resized(.right, to: point(0, 30), within: image)
        #expect(flipped.start == point(0, 10))
        #expect(flipped.end == point(10, 60))

        let both = shape().resized(.bottomRight, to: point(0, 0), within: image)
        #expect(both.start == point(0, 0))
        #expect(both.end == point(10, 10))

        // The handles of the left and of the top edge turn it over as well.
        let left = shape().resized(.left, to: point(150, 30), within: image)
        #expect(left.start == point(110, 10))
        #expect(left.end == point(150, 60))

        let top = shape().resized(.top, to: point(60, 90), within: image)
        #expect(top.start == point(10, 60))
        #expect(top.end == point(110, 90))
    }

    @Test("a handle brought onto the opposite edge leaves the shape on the side it came from")
    func handleOnTheOppositeEdge() {
        let left = shape().resized(.left, to: point(110, 30), within: image)
        #expect(left.start == point(107, 10))
        #expect(left.end == point(110, 60))

        let top = shape().resized(.top, to: point(60, 60), within: image)
        #expect(top.start == point(10, 57))
        #expect(top.end == point(110, 60))

        let right = shape().resized(.right, to: point(10, 30), within: image)
        #expect(right.start == point(10, 10))
        #expect(right.end == point(13, 60))

        let bottom = shape().resized(.bottom, to: point(60, 10), within: image)
        #expect(bottom.start == point(10, 10))
        #expect(bottom.end == point(110, 13))
    }

    @Test("a resize does not make a side shorter than 3 points, and does not leave the image")
    func resizeLimits() {
        let thin = shape().resized(.right, to: point(11, 30), within: image)
        #expect(thin.start == point(10, 10))
        #expect(thin.end == point(13, 60))

        let thinLeft = shape().resized(.left, to: point(109, 30), within: image)
        #expect(thinLeft.start == point(107, 10))
        #expect(thinLeft.end == point(110, 60))

        let outside = shape().resized(.bottomRight, to: point(500, 500), within: image)
        #expect(outside.start == point(10, 10))
        #expect(outside.end == point(200, 100))

        // The edge is where the box is: the handle of the bottom cannot go under the image either.
        let low = shape().resized(.bottom, to: point(60, -40), within: image)
        #expect(low.start == point(10, 0))
        #expect(low.end == point(110, 10))
    }

    @Test("a resize changes the shape only, not the identity, the kind or the look")
    func resizeKeepsTheRest() {
        let original = shape(.ellipse)
        let resized = original.resized(.topLeft, to: point(20, 20), within: image)
        #expect(resized.id == original.id)
        #expect(resized.kind == .ellipse)
        #expect(resized.style == original.style)
    }

    @Test("an arrow's handles are of no use to a rectangle, nor a rectangle's to an arrow")
    func wrongHandles() {
        #expect(shape().resized(.start, to: point(0, 0), within: image) == shape())
        #expect(shape().resized(.end, to: point(0, 0), within: image) == shape())
        #expect(arrow.resized(.topLeft, to: point(0, 0), within: image) == arrow)
        #expect(arrow.resized(.bottom, to: point(0, 0), within: image) == arrow)
    }

    // MARK: Resizing an arrow

    @Test("an arrow's end follows the mouse, and so does its start")
    func arrowEnds() {
        let end = arrow.resized(.end, to: point(150, 80), within: image)
        #expect(end.start == point(10, 10))
        #expect(end.end == point(150, 80))

        let start = arrow.resized(.start, to: point(30, 40), within: image)
        #expect(start.start == point(30, 40))
        #expect(start.end == point(110, 10))

        // Not out of the image.
        let outside = arrow.resized(.end, to: point(900, -900), within: image)
        #expect(outside.end == point(200, 0))
    }

    @Test("an arrow is not made shorter than a drag has to be")
    func arrowStaysLong() {
        // The mouse is 1 from the other end: the arrow is 3 long, towards the mouse.
        let near = arrow.resized(.end, to: point(11, 10), within: image)
        #expect(near.start == point(10, 10))
        #expect(near.end == point(13, 10))

        let nearStart = arrow.resized(.start, to: point(109, 10), within: image)
        #expect(nearStart.start == point(107, 10))
        #expect(nearStart.end == point(110, 10))

        // Right on the other end: the way the arrow went.
        let on = arrow.resized(.end, to: point(10, 10), within: image)
        #expect(on.end == point(13, 10))

        // Where the image leaves no room for the 3 points, nothing changes.
        let edge = Annotation(
            id: 4, kind: .arrow, start: point(199, 50), end: point(100, 50),
            style: AnnotationStyle())
        #expect(edge.resized(.end, to: point(200, 50), within: image) == edge)
    }

    // MARK: Strokes

    /// Three points of a pen or a mosaic: down from (10, 10) to (60, 40) and up to (110, 10).
    private func stroke(_ kind: AnnotationKind = .pen) -> Annotation {
        Annotation(
            id: 6, kind: kind, start: point(10, 10), end: point(110, 10),
            points: [point(10, 10), point(60, 40), point(110, 10)], style: AnnotationStyle())
    }

    @Test("a stroke moves with all its points, and its start and its end with them")
    func moveStroke() {
        for kind in [AnnotationKind.pen, .mosaic] {
            let moved = stroke(kind).moved(by: CGSize(width: 50, height: 20), within: image)
            #expect(moved.points == [point(60, 30), point(110, 60), point(160, 30)])
            #expect(moved.start == point(60, 30))
            #expect(moved.end == point(160, 30))
            #expect(moved.id == 6 && moved.kind == kind)
            #expect(moved.style == stroke(kind).style)
        }
    }

    @Test("a stroke stops at the edge of the image, with every point of it inside")
    func moveStrokeStopsAtTheEdge() {
        // Its box is (10, 10) to (110, 40): the image leaves 90 to the right and 60 down.
        let downRight = stroke().moved(by: CGSize(width: 500, height: 500), within: image)
        #expect(downRight.points == [point(100, 70), point(150, 100), point(200, 70)])
        #expect(downRight.end == point(200, 70))

        let upLeft = stroke().moved(by: CGSize(width: -500, height: -500), within: image)
        #expect(upLeft.points == [point(0, 0), point(50, 30), point(100, 0)])
        #expect(upLeft.start == point(0, 0))
    }

    @Test("a stroke has no handles to resize it by, and stays as it is")
    func resizeStroke() {
        for kind in [AnnotationKind.pen, .mosaic] {
            let original = stroke(kind)
            for handle in [AnnotationHandle.start, .end, .topLeft, .right, .bottom] {
                #expect(original.resized(handle, to: point(150, 80), within: image) == original)
            }
        }
    }
}
