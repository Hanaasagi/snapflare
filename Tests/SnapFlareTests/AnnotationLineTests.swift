import CoreGraphics
import Testing

@testable import SnapFlare

/// The line (F-005, M10.1): an arrow without its head. It is made, hit, moved and resized the
/// way an arrow is, so most of what is checked here is that the two agree, and that the line has
/// nothing that is the head's.
@Suite("AnnotationLine")
struct AnnotationLineTests {
    private let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// From (10, 10) to (110, 10): 100 long, and a medium line is 4 points wide.
    private func line(
        from start: CGPoint? = nil, to end: CGPoint? = nil, width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: 1, kind: .line, start: start ?? point(10, 10), end: end ?? point(110, 10),
            style: AnnotationStyle(color: .red, width: width))
    }

    // MARK: The kind

    @Test("a line has a color and a width, and none of what the other kinds have besides")
    func whatALineUses() {
        let kind = AnnotationKind.line
        #expect(kind.usesColor && kind.usesWidth)
        #expect(!kind.isStroke && !kind.canFill && !kind.hasBackground)
        #expect(!kind.usesEffect && !kind.usesTextSize && !kind.usesDim)
        #expect(kind.rawValue == "line")
    }

    @Test("a line is as thick as an arrow: 2, 4 or 8 points")
    func width() {
        #expect(AnnotationWidth.allCases.map { line(width: $0).lineWidth } == [2, 4, 8])
    }

    // MARK: Making it

    @Test("a drag makes a line from where it began to where it is, in whichever direction")
    func drag() throws {
        let toTheLeft = try #require(
            AnnotationCreation.make(
                id: 1, kind: .line, style: AnnotationStyle(), from: point(150, 80),
                to: point(20, 30), constrained: false, within: bounds))
        #expect(toTheLeft.kind == .line)
        #expect(toTheLeft.start == point(150, 80) && toTheLeft.end == point(20, 30))
        #expect(toTheLeft.points.isEmpty)
    }

    @Test("a click and a drag shorter than three points make nothing")
    func click() {
        for end in [point(50, 50), point(52, 51), point(50, 52.9)] {
            #expect(
                AnnotationCreation.make(
                    id: 1, kind: .line, style: AnnotationStyle(), from: point(50, 50), to: end,
                    constrained: false, within: bounds) == nil, "\(end)")
        }
        #expect(
            AnnotationCreation.make(
                id: 1, kind: .line, style: AnnotationStyle(), from: point(50, 50),
                to: point(53, 50), constrained: false, within: bounds) != nil)
        // It is the length of the drag that counts, and not how far it went in one direction.
        #expect(
            AnnotationCreation.make(
                id: 1, kind: .line, style: AnnotationStyle(), from: point(50, 50),
                to: point(52.5, 52.5), constrained: false, within: bounds) != nil)
    }

    @Test("both ends are kept inside the image")
    func clamped() throws {
        let made = try #require(
            AnnotationCreation.make(
                id: 1, kind: .line, style: AnnotationStyle(), from: point(-20, 50),
                to: point(300, 140), constrained: false, within: bounds))
        #expect(made.start == point(0, 50) && made.end == point(200, 100))
    }

    @Test("with shift the line goes one of the eight ways, and no further than the image")
    func snapping() throws {
        func end(_ to: CGPoint, from start: CGPoint = CGPoint(x: 50, y: 50)) throws -> CGPoint {
            try #require(
                AnnotationCreation.make(
                    id: 1, kind: .line, style: AnnotationStyle(), from: start, to: to,
                    constrained: true, within: bounds)
            ).end
        }
        // Mostly across: flat. Mostly down: straight down. In between: at 45 degrees. The line
        // is as long as the drag was.
        let across = try end(point(150, 60))
        #expect(across.y == 50 && abs(across.x - (50 + hypot(100, 10))) < 1e-9)
        let down = try end(point(55, 90))
        #expect(down.x == 50 && abs(down.y - (50 + hypot(5, 40))) < 1e-9)
        let diagonal = try end(point(100, 95))
        #expect(abs((diagonal.x - 50) - (diagonal.y - 50)) < 1e-9)
        #expect(diagonal.x > 50 && abs(diagonal.x - 50 - hypot(50, 45) * 0.5.squareRoot()) < 1e-9)
        // At 45 degrees up and to the left from (50, 50) the image ends at the top: 50 points.
        let upLeft = try end(point(-100, -100))
        #expect(abs(upLeft.x) < 1e-9 && abs(upLeft.y) < 1e-9)
    }

    // MARK: Where it is

    @Test("the painted box is the two ends with half the width to each side: there is no head")
    func paintedBounds() {
        let flat = line()
        #expect(flat.arrowHead == nil)
        #expect(flat.paintedBounds == CGRect(x: 8, y: 8, width: 104, height: 4))
        let slanted = line(from: point(10, 10), to: point(110, 60), width: .thick)
        #expect(slanted.paintedBounds == CGRect(x: 6, y: 6, width: 108, height: 58))
        #expect(slanted.box == CGRect(x: 10, y: 10, width: 100, height: 50))
    }

    @Test("it is hit on the line, half its width to each side, and round its ends")
    func hitting() {
        let flat = line()
        func distance(_ x: CGFloat, _ y: CGFloat) -> CGFloat { flat.distance(to: point(x, y)) }
        #expect(distance(60, 10) == 0)
        #expect(distance(60, 12) == 0)
        #expect(abs(distance(60, 15) - 3) < 1e-9)
        #expect(distance(10, 10) == 0)
        // Past the end the line is round: 5 from the end is 3 from the line.
        #expect(abs(distance(115, 10) - 3) < 1e-9)
        #expect(abs(distance(5, 10) - 3) < 1e-9)
        // The corner of its box is not on it.
        let slanted = line(from: point(10, 10), to: point(110, 60))
        #expect(slanted.distance(to: point(110, 10)) > 20)
        #expect(slanted.isHit(at: point(60, 36), tolerance: 6))
        #expect(!slanted.isHit(at: point(110, 10), tolerance: 6))
    }

    @Test("the handles are the two ends, the one it ends at before the one it starts at")
    func handles() {
        let flat = line()
        #expect(flat.handlePositions.map(\.handle) == [.end, .start])
        #expect(flat.handlePositions.map(\.position) == [point(110, 10), point(10, 10)])
        #expect(flat.handle(at: point(112, 12), radius: 7) == .end)
        #expect(flat.handle(at: point(8, 9), radius: 7) == .start)
        #expect(flat.handle(at: point(60, 10), radius: 7) == nil)
    }

    // MARK: Changing it

    @Test("moved, it keeps its length and stops at the edge of the image")
    func moving() {
        let moved = line().moved(by: CGSize(width: 30, height: 20), within: bounds)
        #expect(moved.start == point(40, 30) && moved.end == point(140, 30))
        let stopped = line().moved(by: CGSize(width: 500, height: -500), within: bounds)
        #expect(stopped.start == point(100, 0) && stopped.end == point(200, 0))
        #expect(stopped.kind == .line)
    }

    @Test("a handle moves its end and the other end stays")
    func resizing() {
        let longer = line().resized(.end, to: point(180, 70), within: bounds)
        #expect(longer.start == point(10, 10) && longer.end == point(180, 70))
        let other = line().resized(.start, to: point(30, 90), within: bounds)
        #expect(other.start == point(30, 90) && other.end == point(110, 10))
        // Out of the image the end stops at its edge.
        let outside = line().resized(.end, to: point(400, 400), within: bounds)
        #expect(outside.end == point(200, 100))
    }

    @Test("an end is not taken closer than a drag has to be, and the handles of a box do nothing")
    func shortest() {
        let near = line().resized(.end, to: point(11, 10), within: bounds)
        #expect(abs(hypot(near.end.x - near.start.x, near.end.y - near.start.y) - 3) < 1e-9)
        #expect(line().resized(.topLeft, to: point(0, 0), within: bounds) == line())
        #expect(line().resized(.right, to: point(190, 10), within: bounds) == line())
    }
}
