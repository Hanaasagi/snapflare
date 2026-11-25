import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("AnnotationGeometry")
struct AnnotationGeometryTests {
    private func annotation(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint,
        width: AnnotationWidth = .medium, filled: Bool = false
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: start, end: end,
            style: AnnotationStyle(color: .red, width: width, isFilled: filled))
    }

    /// 100 × 50 at (10, 10), a medium line (4 points, so 2 to each side of the edge).
    private func shape(_ kind: AnnotationKind, filled: Bool = false) -> Annotation {
        annotation(kind, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 60), filled: filled)
    }

    /// From (10, 10) to (110, 10): 100 long, with a head from x = 88 on.
    private var arrow: Annotation {
        annotation(.arrow, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 10))
    }

    /// A pen or a mosaic through `points`; a medium line is 4 points wide, a medium brush 28.
    private func stroke(
        _ kind: AnnotationKind, _ points: [CGPoint], width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points, style: AnnotationStyle(color: .red, width: width))
    }

    /// A pen line through `points`.
    private func stroke(_ points: [CGPoint], width: AnnotationWidth = .medium) -> Annotation {
        stroke(.pen, points, width: width)
    }

    /// Down to the right and up again: from (10, 10) by (60, 40) to (110, 10).
    private var zigzag: [CGPoint] {
        [CGPoint(x: 10, y: 10), CGPoint(x: 60, y: 40), CGPoint(x: 110, y: 10)]
    }

    /// Along the top: (10, 10) to (110, 10), which is only two points.
    private var along: [CGPoint] { [CGPoint(x: 10, y: 10), CGPoint(x: 110, y: 10)] }

    private func expectDistance(
        _ annotation: Annotation, _ x: CGFloat, _ y: CGFloat, is expected: CGFloat
    ) {
        let distance = annotation.distance(to: CGPoint(x: x, y: y))
        #expect(
            abs(distance - expected) < 1e-9, "(\(x), \(y)) is \(distance) away, not \(expected)")
    }

    // MARK: Box

    @Test("the box is the rectangle through the two points, whichever way they were dragged")
    func box() {
        let up = annotation(.rectangle, from: CGPoint(x: 110, y: 60), to: CGPoint(x: 10, y: 10))
        #expect(up.box == CGRect(x: 10, y: 10, width: 100, height: 50))
        #expect(shape(.ellipse).box == up.box)
        #expect(arrow.box == CGRect(x: 10, y: 10, width: 100, height: 0))
    }

    @Test("only an arrow has a head")
    func arrowHead() {
        #expect(arrow.arrowHead != nil)
        #expect(shape(.rectangle).arrowHead == nil)
        #expect(shape(.ellipse).arrowHead == nil)
        // The head follows the width of the line of the annotation: 38 points long for a thick one.
        var thick = arrow
        thick.style.width = .thick
        #expect(thick.arrowHead?.base.x == 72)
    }

    @Test("the painted bounds hold the line with its width, and for an arrow the head's corners")
    func paintedBounds() {
        // A medium line is 4 points wide: 2 beyond the edge of the box.
        #expect(shape(.rectangle).paintedBounds == CGRect(x: 8, y: 8, width: 104, height: 54))
        #expect(shape(.ellipse).paintedBounds == shape(.rectangle).paintedBounds)

        // The head of this arrow is 22 long and 19.8 wide, so it sticks out 9.9 to each side of
        // the line, and 2 more for the width of the line; the line starts and ends 2 beyond its
        // points.
        let bounds = arrow.paintedBounds
        #expect(bounds.minX == 8)
        #expect(bounds.maxX == 112)
        #expect(abs(bounds.minY - (10 - 9.9 - 2)) < 1e-9)
        #expect(abs(bounds.maxY - (10 + 9.9 + 2)) < 1e-9)

        // An arrow that goes down has its head stick out to the sides.
        let down = annotation(.arrow, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 110))
        let downBounds = down.paintedBounds
        #expect(abs(downBounds.minX - (10 - 9.9 - 2)) < 1e-9)
        #expect(abs(downBounds.maxX - (10 + 9.9 + 2)) < 1e-9)
        #expect(downBounds.minY == 8)
        #expect(downBounds.maxY == 112)
    }

    // MARK: Hitting a rectangle

    @Test("the outline of a rectangle is hit, half its width to each side of the edge")
    func rectangleOutline() {
        let rectangle = shape(.rectangle)
        expectDistance(rectangle, 10, 30, is: 0)  // on the edge
        expectDistance(rectangle, 12, 30, is: 0)  // 2 inside: the line is 2 to each side
        expectDistance(rectangle, 8, 30, is: 0)  // 2 outside
        expectDistance(rectangle, 15, 30, is: 3)
        expectDistance(rectangle, 0, 30, is: 8)
        expectDistance(rectangle, 60, 35, is: 23)  // the middle: 25 from the nearest edge
        expectDistance(rectangle, 0, 0, is: hypot(10, 10) - 2)  // off a corner
    }

    @Test("the inside of a rectangle that is not filled is not hit, the inside of a filled one is")
    func rectangleInside() {
        let point = CGPoint(x: 60, y: 35)
        #expect(!shape(.rectangle).isHit(at: point, tolerance: 6))
        #expect(shape(.rectangle, filled: true).isHit(at: point, tolerance: 0))
        // A filled shape reaches the same half line width outside its edge as an outline.
        expectDistance(shape(.rectangle, filled: true), 8, 30, is: 0)
        expectDistance(shape(.rectangle, filled: true), 0, 30, is: 8)
    }

    @Test("the reach of the mouse counts: the hit is on the edge of the tolerance")
    func tolerance() {
        let rectangle = shape(.rectangle)
        let point = CGPoint(x: 15, y: 30)  // 3 from what is painted
        #expect(rectangle.isHit(at: point, tolerance: 3))
        #expect(!rectangle.isHit(at: point, tolerance: 2.99))
    }

    // MARK: Hitting an ellipse

    @Test("the outline of an ellipse is hit on the edge, not in the middle")
    func ellipseOutline() {
        let ellipse = shape(.ellipse)  // centre (60, 35), radii 50 and 25
        expectDistance(ellipse, 110, 35, is: 0)
        expectDistance(ellipse, 10, 35, is: 0)
        expectDistance(ellipse, 60, 10, is: 0)
        expectDistance(ellipse, 60, 60, is: 0)
        expectDistance(ellipse, 60, 35, is: 23)  // the middle: 25 from the edge
        // The corner of its box is outside it.
        #expect(!ellipse.isHit(at: CGPoint(x: 10, y: 10), tolerance: 6))
    }

    @Test("near the edge of an ellipse the mouse hits when it is about as close as the tolerance")
    func ellipseNearTheEdge() {
        let ellipse = shape(.ellipse)
        // 3 outside the edge at (113, 35): 1 from the line, which reaches 2.
        #expect(ellipse.isHit(at: CGPoint(x: 113, y: 35), tolerance: 2))
        #expect(!ellipse.isHit(at: CGPoint(x: 113, y: 35), tolerance: 0.5))
        // 3 inside at (107, 35).
        #expect(ellipse.isHit(at: CGPoint(x: 107, y: 35), tolerance: 2))
        #expect(!ellipse.isHit(at: CGPoint(x: 200, y: 35), tolerance: 6))
    }

    @Test("inside a flat ellipse no point is farther from the edge than half its height")
    func flatEllipse() {
        // 100 wide and 10 high, centre (60, 15). The edge is at most 5 away from a point inside
        // (3 once the 2 points of the line are taken off), where the first-order estimate alone
        // would say 12 for a point 1 below the middle line.
        let flat = annotation(.ellipse, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 20))
        expectDistance(flat, 60, 16, is: 3)
        expectDistance(flat, 30, 15, is: 3)
        #expect(flat.isHit(at: CGPoint(x: 60, y: 16), tolerance: 6))
    }

    @Test("a filled ellipse is hit anywhere inside")
    func ellipseInside() {
        let ellipse = shape(.ellipse, filled: true)
        #expect(ellipse.isHit(at: CGPoint(x: 60, y: 35), tolerance: 0))
        #expect(ellipse.isHit(at: CGPoint(x: 100, y: 35), tolerance: 0))
        #expect(!ellipse.isHit(at: CGPoint(x: 10, y: 10), tolerance: 6))
    }

    // MARK: Hitting an arrow

    @Test("the line of an arrow is hit, half its width to each side")
    func arrowLine() {
        expectDistance(arrow, 50, 10, is: 0)
        expectDistance(arrow, 50, 12, is: 0)
        expectDistance(arrow, 50, 14, is: 2)
        expectDistance(arrow, 50, 40, is: 28)
        // Beyond the start the line ends.
        expectDistance(arrow, 3, 10, is: 5)
    }

    @Test("the head of an arrow is hit where the line is not")
    func arrowHeadIsHit() {
        // Inside the head and 12 points from where the line ends.
        let inside = CGPoint(x: 100, y: 13)
        expectDistance(arrow, inside.x, inside.y, is: 0)
        // Just outside its slanted edge: about 1.4 from it.
        #expect(arrow.isHit(at: CGPoint(x: 100, y: 16), tolerance: 2))
        #expect(!arrow.isHit(at: CGPoint(x: 100, y: 16), tolerance: 1))
        // Beyond the tip.
        expectDistance(arrow, 115, 10, is: 5)
        #expect(!arrow.isHit(at: CGPoint(x: 125, y: 10), tolerance: 6))
    }

    @Test("an arrow that is shorter than its head is all head, and is not hit far away")
    func shortArrow() {
        // 10 long, with a head of 22: the head begins where the arrow does, so there is no line.
        let short = annotation(.arrow, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 20, y: 10))
        #expect(short.isHit(at: CGPoint(x: 15, y: 10), tolerance: 0))
        expectDistance(short, 100, 10, is: 80)
        #expect(!short.isHit(at: CGPoint(x: 100, y: 10), tolerance: 6))
    }

    @Test("an arrow of no length is a dot as wide as its line")
    func arrowOfNoLength() {
        let dot = annotation(.arrow, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 10))
        #expect(dot.arrowHead == nil)
        expectDistance(dot, 10, 10, is: 0)
        expectDistance(dot, 11, 10, is: 0)
        expectDistance(dot, 15, 10, is: 3)
    }

    @Test("a thin arrow is as hard to hit as its line is thin")
    func thinArrow() {
        var thin = arrow
        thin.style.width = .thin
        expectDistance(thin, 50, 12, is: 1)
        var thick = arrow
        thick.style.width = .thick
        expectDistance(thick, 50, 12, is: 0)
    }

    // MARK: Handles

    @Test("a rectangle has eight handles: the corners and the middles of the edges")
    func rectangleHandles() throws {
        let positions = Dictionary(
            uniqueKeysWithValues: shape(.rectangle).handlePositions.map { ($0.handle, $0.position) }
        )
        #expect(positions.count == 8)
        #expect(positions[.topLeft] == CGPoint(x: 10, y: 10))
        #expect(positions[.topRight] == CGPoint(x: 110, y: 10))
        #expect(positions[.bottomRight] == CGPoint(x: 110, y: 60))
        #expect(positions[.bottomLeft] == CGPoint(x: 10, y: 60))
        #expect(positions[.top] == CGPoint(x: 60, y: 10))
        #expect(positions[.right] == CGPoint(x: 110, y: 35))
        #expect(positions[.bottom] == CGPoint(x: 60, y: 60))
        #expect(positions[.left] == CGPoint(x: 10, y: 35))
        #expect(shape(.ellipse).handlePositions.count == 8)
    }

    @Test("an arrow has two handles: its start and its tip")
    func arrowHandles() {
        let positions = Dictionary(
            uniqueKeysWithValues: arrow.handlePositions.map { ($0.handle, $0.position) })
        #expect(positions.count == 2)
        #expect(positions[.start] == CGPoint(x: 10, y: 10))
        #expect(positions[.end] == CGPoint(x: 110, y: 10))
    }

    @Test("the mouse takes the handle it is near")
    func handleAtPoint() {
        let rectangle = shape(.rectangle)
        #expect(rectangle.handle(at: CGPoint(x: 12, y: 12), radius: 7) == .topLeft)
        #expect(rectangle.handle(at: CGPoint(x: 60, y: 14), radius: 7) == .top)
        #expect(rectangle.handle(at: CGPoint(x: 112, y: 34), radius: 7) == .right)
        #expect(rectangle.handle(at: CGPoint(x: 108, y: 58), radius: 7) == .bottomRight)
        // The middle and the stretches between the handles are not handles.
        #expect(rectangle.handle(at: CGPoint(x: 60, y: 35), radius: 7) == nil)
        #expect(rectangle.handle(at: CGPoint(x: 35, y: 10), radius: 7) == nil)
        // The radius counts, and is included.
        #expect(rectangle.handle(at: CGPoint(x: 17, y: 10), radius: 7) == .topLeft)
        #expect(rectangle.handle(at: CGPoint(x: 17.1, y: 10), radius: 7) == nil)

        #expect(arrow.handle(at: CGPoint(x: 108, y: 12), radius: 7) == .end)
        #expect(arrow.handle(at: CGPoint(x: 12, y: 8), radius: 7) == .start)
        #expect(arrow.handle(at: CGPoint(x: 60, y: 10), radius: 7) == nil)
    }

    @Test("with handles on top of each other the nearest wins, and then the first")
    func overlappingHandles() {
        // A 10 × 10 square: the handle in the middle of each edge is 5 from its centre.
        let small = annotation(.rectangle, from: .zero, to: CGPoint(x: 10, y: 10))
        #expect(small.handle(at: CGPoint(x: 1, y: 1), radius: 7) == .topLeft)
        #expect(small.handle(at: CGPoint(x: 9, y: 5), radius: 7) == .right)
        #expect(small.handle(at: CGPoint(x: 5, y: 5), radius: 7) == .top)

        // A tiny arrow: the tip, not the start.
        let tiny = annotation(.arrow, from: .zero, to: CGPoint(x: 4, y: 0))
        #expect(tiny.handle(at: CGPoint(x: 2, y: 0), radius: 7) == .end)
    }

    // MARK: Strokes

    @Test("the box of a stroke holds all its points, and its line is as wide as its kind says")
    func strokeBox() {
        for kind in [AnnotationKind.pen, .mosaic] {
            #expect(stroke(kind, zigzag).box == CGRect(x: 10, y: 10, width: 100, height: 30))
        }
        #expect(stroke([CGPoint(x: 5, y: 7)]).box == CGRect(x: 5, y: 7, width: 0, height: 0))
        // The start and the end of a stroke are only where it began and where it ended.
        let backwards = stroke([CGPoint(x: 80, y: 50), CGPoint(x: 20, y: 70), CGPoint(x: 40, y: 5)])
        #expect(backwards.box == CGRect(x: 20, y: 5, width: 60, height: 65))

        #expect(stroke(zigzag).lineWidth == 4)
        #expect(stroke(.mosaic, zigzag).lineWidth == 28)
        #expect(stroke(.mosaic, zigzag, width: .thick).lineWidth == 48)
        #expect(arrow.lineWidth == 4)
    }

    @Test("a stroke has no head, and its painted bounds are its box with half the width round it")
    func strokePaintedBounds() {
        #expect(stroke(zigzag).arrowHead == nil)
        #expect(stroke(zigzag).paintedBounds == CGRect(x: 8, y: 8, width: 104, height: 34))
        #expect(
            stroke(.mosaic, zigzag).paintedBounds == CGRect(x: -4, y: -4, width: 128, height: 58))
        #expect(
            stroke(zigzag, width: .thick).paintedBounds
                == CGRect(x: 6, y: 6, width: 108, height: 38))
    }

    @Test("a stroke is hit along its path, half its width to each side, and between its points")
    func strokeIsHitAlongThePath() {
        let line = stroke(along)
        expectDistance(line, 60, 10, is: 0)  // between the two points
        expectDistance(line, 60, 12, is: 0)  // 2 off: the line reaches 2 to each side
        expectDistance(line, 60, 15, is: 3)
        expectDistance(line, 3, 10, is: 5)  // past the start the line ends
        expectDistance(line, 0, 0, is: hypot(10, 10) - 2)

        // A brush is 28 wide: it is hit 14 off the path, and the reach of the mouse comes after.
        let brush = stroke(.mosaic, along)
        expectDistance(brush, 60, 24, is: 0)
        expectDistance(brush, 60, 30, is: 6)
        #expect(brush.isHit(at: CGPoint(x: 60, y: 30), tolerance: 6))
        #expect(!brush.isHit(at: CGPoint(x: 60, y: 30), tolerance: 5.9))
    }

    @Test("a stroke that bends is hit near whichever of its parts is nearest")
    func strokeBends() {
        let bent = stroke([CGPoint(x: 10, y: 10), CGPoint(x: 60, y: 10), CGPoint(x: 60, y: 60)])
        expectDistance(bent, 60, 35, is: 0)  // on the second part
        expectDistance(bent, 50, 35, is: 8)  // 10 from the second, 25 from the first, less 2
        expectDistance(bent, 70, 5, is: hypot(10, 5) - 2)  // round the corner
        expectDistance(bent, 35, 10, is: 0)  // on the first
    }

    @Test("a stroke of one point is a dot, and one of no points is not hit anywhere")
    func strokeOfOnePoint() {
        let dot = stroke([CGPoint(x: 10, y: 10)])
        expectDistance(dot, 10, 10, is: 0)
        expectDistance(dot, 15, 10, is: 3)

        let nothing = stroke([])
        #expect(nothing.distance(to: CGPoint(x: 0, y: 0)) == .infinity)
        #expect(!nothing.isHit(at: CGPoint(x: 0, y: 0), tolerance: 1000))
    }

    @Test("a stroke has no handles")
    func strokeHasNoHandles() {
        for kind in [AnnotationKind.pen, .mosaic] {
            let drawn = stroke(kind, zigzag)
            #expect(drawn.handlePositions.isEmpty)
            #expect(drawn.handle(at: CGPoint(x: 10, y: 10), radius: 1000) == nil)
            #expect(drawn.handle(at: CGPoint(x: 60, y: 40), radius: 1000) == nil)
        }
    }
}
