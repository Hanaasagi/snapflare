import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("AnnotationCreation")
struct AnnotationCreationTests {
    private let image = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func make(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint, constrained: Bool = false,
        style: AnnotationStyle = AnnotationStyle()
    ) -> Annotation? {
        AnnotationCreation.make(
            id: 5, kind: kind, style: style, from: start, to: end, constrained: constrained,
            within: image)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: A click makes nothing

    @Test("a drag of less than 3 points is a click and makes nothing")
    func clicks() {
        #expect(make(.arrow, from: point(10, 10), to: point(11, 11)) == nil)
        #expect(make(.arrow, from: point(10, 10), to: point(10, 10)) == nil)
        #expect(make(.rectangle, from: point(10, 10), to: point(12, 12)) == nil)
        #expect(make(.ellipse, from: point(10, 10), to: point(10, 10)) == nil)
        // An arrow is 3 long, a rectangle 3 along one side; that is a drag.
        #expect(make(.arrow, from: point(10, 10), to: point(13, 10)) != nil)
        #expect(make(.rectangle, from: point(10, 10), to: point(13, 10)) != nil)
        // The diagonal of 2 × 2 is 2.8: still a click for an arrow, too.
        #expect(make(.arrow, from: point(10, 10), to: point(12, 12)) == nil)
    }

    // MARK: What it makes

    @Test("an arrow keeps its two ends the way they were dragged")
    func arrowEnds() throws {
        let arrow = try #require(make(.arrow, from: point(50, 50), to: point(10, 20)))
        #expect(arrow.kind == .arrow)
        #expect(arrow.start == point(50, 50))
        #expect(arrow.end == point(10, 20))
    }

    @Test("a rectangle has its top left corner first, whichever way it was dragged")
    func boxIsNormalized() throws {
        for (from, to) in [
            (point(110, 60), point(10, 10)), (point(10, 10), point(110, 60)),
            (point(110, 10), point(10, 60)), (point(10, 60), point(110, 10)),
        ] {
            let rectangle = try #require(make(.rectangle, from: from, to: to))
            #expect(rectangle.start == point(10, 10))
            #expect(rectangle.end == point(110, 60))
        }
    }

    @Test("the new annotation has the id and the style it was given")
    func idAndStyle() throws {
        let style = AnnotationStyle(color: .blue, width: .thick, isFilled: true)
        let ellipse = try #require(
            make(.ellipse, from: point(10, 10), to: point(60, 40), style: style))
        #expect(ellipse.id == 5)
        #expect(ellipse.kind == .ellipse)
        #expect(ellipse.style == style)
    }

    // MARK: Inside the image

    @Test("the two ends are kept inside the image")
    func insideTheImage() throws {
        let rectangle = try #require(make(.rectangle, from: point(-20, 30), to: point(500, 400)))
        #expect(rectangle.start == point(0, 30))
        #expect(rectangle.end == point(200, 100))

        let arrow = try #require(make(.arrow, from: point(-5, -5), to: point(300, 50)))
        #expect(arrow.start == point(0, 0))
        #expect(arrow.end == point(200, 50))
    }

    // MARK: No thread

    @Test("a side is never shorter than 3 points, in the direction of the drag")
    func minimumSide() throws {
        // 50 along x but 1 along y: the height is 3.
        let down = try #require(make(.rectangle, from: point(10, 10), to: point(60, 11)))
        #expect(down.start == point(10, 10))
        #expect(down.end == point(60, 13))

        let up = try #require(make(.ellipse, from: point(10, 50), to: point(60, 49)))
        #expect(up.start == point(10, 47))
        #expect(up.end == point(60, 50))

        // Right on the line: the way it was going, which is down and to the right when nothing is.
        let flat = try #require(make(.rectangle, from: point(10, 10), to: point(60, 10)))
        #expect(flat.start == point(10, 10))
        #expect(flat.end == point(60, 13))
    }

    @Test("a thread at the edge of the image goes the other way, into the image")
    func minimumSideAtTheEdge() throws {
        let rectangle = try #require(make(.rectangle, from: point(10, 99), to: point(60, 100)))
        #expect(rectangle.start == point(10, 96))
        #expect(rectangle.end == point(60, 99))
    }

    @Test("an image that is narrower than a side is not left by it")
    func narrowImage() throws {
        let narrow = CGRect(x: 0, y: 0, width: 2, height: 100)
        let rectangle = try #require(
            AnnotationCreation.make(
                id: 5, kind: .rectangle, style: AnnotationStyle(), from: point(0, 10),
                to: point(2, 50), constrained: false, within: narrow))
        #expect(rectangle.start == point(0, 10))
        #expect(rectangle.end == point(2, 50))
    }

    // MARK: ⇧

    @Test("with ⇧ a rectangle is a square, as large as the longer side of the drag")
    func square() throws {
        let down = try #require(
            make(.rectangle, from: point(10, 10), to: point(60, 40), constrained: true))
        #expect(down.start == point(10, 10))
        #expect(down.end == point(60, 60))

        // To the upper left, and a circle for an ellipse.
        let up = try #require(
            make(.ellipse, from: point(100, 90), to: point(60, 70), constrained: true))
        #expect(up.start == point(60, 50))
        #expect(up.end == point(100, 90))
    }

    @Test("a square stops where the image does")
    func squareAtTheEdge() throws {
        // 40 across and 70 down, but there are only 50 points to the right.
        let square = try #require(
            make(.rectangle, from: point(150, 20), to: point(190, 90), constrained: true))
        #expect(square.start == point(150, 20))
        #expect(square.end == point(200, 70))
    }

    @Test("a square stops where the image does, to the left as well")
    func squareAtTheLeftEdge() throws {
        // 50 across to the left and 70 down, but there are only 50 points to the left.
        let square = try #require(
            make(.rectangle, from: point(50, 20), to: point(0, 90), constrained: true))
        #expect(square.start == point(0, 20))
        #expect(square.end == point(50, 70))
    }

    @Test("with ⇧ an arrow snaps to the nearest multiple of 45°")
    func arrowSnaps() throws {
        // Nearly flat: 50 across, 4 down. The length stays, the direction is exactly 0°.
        let flat = try #require(
            make(.arrow, from: point(10, 10), to: point(60, 14), constrained: true))
        #expect(flat.end.y == 10)
        #expect(abs(flat.end.x - (10 + hypot(50, 4))) < 1e-9)

        // Nearly 45°: 50 across, 45 down.
        let diagonal = try #require(
            make(.arrow, from: point(10, 10), to: point(60, 55), constrained: true))
        let reach = hypot(50, 45) * 0.5.squareRoot()
        #expect(abs(diagonal.end.x - (10 + reach)) < 1e-9)
        #expect(diagonal.end.x == diagonal.end.y)

        // Nearly straight up, and to the left.
        let up = try #require(
            make(.arrow, from: point(50, 50), to: point(53, 5), constrained: true))
        #expect(up.end.x == 50)
        #expect(abs(up.end.y - (50 - hypot(3, 45))) < 1e-9)
        let left = try #require(
            make(.arrow, from: point(100, 50), to: point(40, 52), constrained: true))
        #expect(left.end.y == 50)
        #expect(left.end.x < 100)
        let upLeft = try #require(
            make(.arrow, from: point(100, 50), to: point(60, 12), constrained: true))
        #expect(upLeft.end.x < 100 && upLeft.end.y < 50)
        #expect(abs((100 - upLeft.end.x) - (50 - upLeft.end.y)) < 1e-9)
    }

    @Test("with ⇧ an arrow snaps to each of the eight directions", arguments: Array(0..<8))
    func arrowSnapsEverywhere(step: Int) throws {
        let angle = CGFloat(step) * .pi / 4
        // A drag of 30 points, about 10° to either side of the direction.
        for offset in [-0.17, 0.17] as [CGFloat] {
            let target = point(100 + 30 * cos(angle + offset), 50 + 30 * sin(angle + offset))
            let arrow = try #require(
                make(.arrow, from: point(100, 50), to: target, constrained: true))
            #expect(abs(arrow.end.x - (100 + 30 * cos(angle))) < 1e-9)
            #expect(abs(arrow.end.y - (50 + 30 * sin(angle))) < 1e-9)
        }
    }

    @Test("a snapped diagonal stops at the first edge it meets, and stays diagonal")
    func diagonalStopsAtAnEdge() throws {
        // Down to the right: 50 points to the right edge, 80 to the bottom.
        let right = try #require(
            make(.arrow, from: point(150, 20), to: point(200, 95), constrained: true))
        #expect(abs(right.end.x - 200) < 1e-9)
        #expect(abs(right.end.y - 70) < 1e-9)

        // Down to the left: 50 points to the left edge.
        let left = try #require(
            make(.arrow, from: point(50, 20), to: point(0, 95), constrained: true))
        #expect(abs(left.end.x - 0) < 1e-9)
        #expect(abs(left.end.y - 70) < 1e-9)

        // Up to the right: 30 points to the top edge.
        let top = try #require(
            make(.arrow, from: point(100, 30), to: point(160, 0), constrained: true))
        #expect(abs(top.end.x - 130) < 1e-9)
        #expect(abs(top.end.y - 0) < 1e-9)
    }

    @Test("a snapped arrow does not leave the image")
    func arrowSnapsInside() throws {
        let arrow = try #require(
            make(.arrow, from: point(10, 10), to: point(500, 12), constrained: true))
        #expect(arrow.end == point(200, 10))

        // The drag was long, but the diagonal has only 90 points of room.
        let diagonal = try #require(
            make(.arrow, from: point(10, 10), to: point(150, 95), constrained: true))
        #expect(diagonal.end.y <= 100)
        #expect(abs(diagonal.end.x - 10 - (diagonal.end.y - 10)) < 1e-9)
    }

    // MARK: Strokes

    private func stroke(
        _ kind: AnnotationKind, _ points: [CGPoint], style: AnnotationStyle = AnnotationStyle()
    ) -> Annotation? {
        AnnotationCreation.stroke(id: 5, kind: kind, style: style, through: points)
    }

    @Test("a stroke is the points of the drag, from the first to the last")
    func strokePoints() throws {
        let points = [point(10, 10), point(20, 14), point(40, 30)]
        for kind in [AnnotationKind.pen, .mosaic] {
            let style = AnnotationStyle(color: .blue, width: .thick)
            let made = try #require(stroke(kind, points, style: style))
            #expect(made.id == 5)
            #expect(made.kind == kind)
            #expect(made.points == points)
            #expect(made.start == point(10, 10))
            #expect(made.end == point(40, 30))
            #expect(made.style == style)
        }
    }

    @Test("a stroke that has not gone 3 points from where it began is a click and makes nothing")
    func strokeClicks() {
        for kind in [AnnotationKind.pen, .mosaic] {
            #expect(stroke(kind, []) == nil)
            #expect(stroke(kind, [point(10, 10)]) == nil)
            #expect(stroke(kind, [point(10, 10), point(12, 10), point(12, 11)]) == nil)
            // The diagonal of 2 × 2 is 2.8: still a click.
            #expect(stroke(kind, [point(10, 10), point(11, 11), point(12, 12)]) == nil)
            // 3 along is a drag.
            #expect(stroke(kind, [point(10, 10), point(13, 10)]) != nil)
        }
    }

    @Test("a stroke that goes out and comes back is a stroke: how far it went counts")
    func strokeThatComesBack() {
        let there = stroke(.pen, [point(10, 10), point(30, 10), point(10, 10)])
        #expect(there != nil)
        #expect(there?.start == point(10, 10))
        #expect(there?.end == point(10, 10))
    }

    @Test("only a pen and a mosaic are strokes, and a stroke is not made from two points")
    func strokeKindsOnly() {
        let points = [point(10, 10), point(50, 50)]
        for kind in [AnnotationKind.arrow, .rectangle, .ellipse] {
            #expect(stroke(kind, points) == nil)
        }
        for kind in [AnnotationKind.pen, .mosaic] {
            #expect(make(kind, from: point(10, 10), to: point(50, 50)) == nil)
            #expect(make(kind, from: point(10, 10), to: point(50, 50), constrained: true) == nil)
        }
    }
}
