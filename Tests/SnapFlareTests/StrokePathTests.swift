import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("StrokePath")
struct StrokePathTests {
    private struct Element {
        let type: CGPathElementType
        let points: [CGPoint]
    }

    private func elements(of path: CGPath) -> [Element] {
        var result: [Element] = []
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            let count =
                switch element.type {
                case .moveToPoint, .addLineToPoint: 1
                case .addQuadCurveToPoint: 2
                case .addCurveToPoint: 3
                default: 0
                }
            let points = (0..<count).map { element.points[$0] }
            result.append(Element(type: element.type, points: points))
        }
        return result
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: The line

    @Test("two points are a straight line")
    func twoPoints() throws {
        let path = StrokePath.path(through: [point(10, 20), point(70, 50)])
        let parts = elements(of: path)
        #expect(parts.map(\.type) == [.moveToPoint, .addLineToPoint])
        try #require(parts.count == 2)
        #expect(parts[0].points == [point(10, 20)])
        #expect(parts[1].points == [point(70, 50)])
    }

    @Test("more points are curves between the middles, and a straight bit at each end")
    func throughTheMiddles() throws {
        // Three points are the least that bend: one curve, round the middle one.
        let three = elements(
            of: StrokePath.path(through: [point(0, 0), point(40, 0), point(40, 40)]))
        #expect(
            three.map(\.type) == [
                .moveToPoint, .addLineToPoint, .addQuadCurveToPoint, .addLineToPoint,
            ])
        try #require(three.count == 4)
        #expect(three[1].points == [point(20, 0)])
        #expect(three[2].points == [point(40, 0), point(40, 20)])
        #expect(three[3].points == [point(40, 40)])

        let points = [point(0, 0), point(40, 0), point(40, 40), point(80, 40)]
        let parts = elements(of: StrokePath.path(through: points))
        #expect(
            parts.map(\.type) == [
                .moveToPoint, .addLineToPoint, .addQuadCurveToPoint, .addQuadCurveToPoint,
                .addLineToPoint,
            ])
        // A wrong number of parts has to fail the test here, not crash it at an index below.
        try #require(parts.count == 5)
        #expect(parts[0].points == [point(0, 0)])
        // Straight to the middle of the first two.
        #expect(parts[1].points == [point(20, 0)])
        // Each curve ends at the middle of the next two and bends round the point between: the
        // control point comes first.
        #expect(parts[2].points == [point(40, 0), point(40, 20)])
        #expect(parts[3].points == [point(40, 40), point(60, 40)])
        // And straight on to the last point.
        #expect(parts[4].points == [point(80, 40)])
    }

    @Test("the line starts at the first point and ends at the last, however many there are")
    func ends() {
        for count in [2, 3, 4, 10, 200] {
            let points = (0..<count).map { point(CGFloat($0) * 3, CGFloat(($0 * 7) % 11)) }
            let path = StrokePath.path(through: points)
            let parts = elements(of: path)
            #expect(parts.first?.points == [points[0]], "\(count) points")
            #expect(parts.last?.points == [points[count - 1]], "\(count) points")
            #expect(path.currentPoint == points[count - 1], "\(count) points")
        }
    }

    @Test("the curves do not leave the box the points are in")
    func staysInTheBox() {
        let points = (0..<60).map { point(CGFloat($0) * 4, 50 + 40 * sin(CGFloat($0) / 3)) }
        let box = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let path = StrokePath.path(through: points)
        #expect(box.insetBy(dx: -1e-9, dy: -1e-9).contains(path.boundingBoxOfPath))
    }

    @Test("without points there is no line, and with one there is a dot")
    func fewPoints() {
        #expect(StrokePath.path(through: []).isEmpty)
        let dot = StrokePath.outline(of: [point(30, 30)], width: 10)
        #expect(dot.contains(point(30, 30)))
        #expect(dot.contains(point(34, 30)))
        #expect(!dot.contains(point(36, 30)))
    }

    // MARK: The outline

    @Test("the outline is as wide as the brush, with round ends")
    func outline() {
        let area = StrokePath.outline(of: [point(20, 50), point(80, 50)], width: 10)
        #expect(area.contains(point(50, 50)))
        // 5 points to each side of the line.
        #expect(area.contains(point(50, 54.5)))
        #expect(area.contains(point(50, 45.5)))
        #expect(!area.contains(point(50, 55.5)))
        #expect(!area.contains(point(50, 44.5)))
        // 5 points past each end, round: not in the corner of the square.
        #expect(area.contains(point(84.5, 50)))
        #expect(!area.contains(point(85.5, 50)))
        #expect(area.contains(point(15.5, 50)))
        #expect(!area.contains(point(14.5, 50)))
        #expect(!area.contains(point(84.5, 54.5)))
        #expect(!area.contains(point(15.5, 45.5)))
    }

    @Test("where the line crosses itself the area has no hole")
    func crossing() {
        // A cross made in one stroke: the middle is gone over twice.
        let points = [point(0, 0), point(100, 100), point(100, 0), point(0, 100)]
        let area = StrokePath.outline(of: points, width: 20)
        #expect(area.contains(point(50, 50), using: .winding))
        #expect(area.contains(point(50, 58), using: .winding))
        #expect(area.contains(point(58, 50), using: .winding))
    }
}
