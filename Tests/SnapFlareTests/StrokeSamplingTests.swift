import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("StrokeSampling")
struct StrokeSamplingTests {
    private let bounds = CGRect(x: 0, y: 0, width: 100, height: 60)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func add(_ x: CGFloat, _ y: CGFloat, to points: inout [CGPoint], isLast: Bool = false) {
        StrokeSampling.add(point(x, y), to: &points, within: bounds, isLast: isLast)
    }

    @Test("the first point is always kept")
    func first() {
        var points: [CGPoint] = []
        add(10, 20, to: &points)
        #expect(points == [point(10, 20)])
    }

    @Test("a point is kept from a point's distance on, and left out when it is nearer")
    func minimumStep() {
        #expect(StrokeSampling.minimumStep == 1)
        var points = [point(10, 10)]
        add(10.9, 10, to: &points)
        #expect(points.count == 1)
        add(11, 10, to: &points)
        #expect(points == [point(10, 10), point(11, 10)])
        // The distance is the length, not the larger of the two sides.
        add(11.7, 10.7, to: &points)
        #expect(points.count == 2)
        add(11.8, 10.8, to: &points)
        #expect(points.count == 3)
    }

    @Test("a slow drag is not lost: the steps add up from the last point that was kept")
    func slowDrag() {
        var points = [point(0, 0)]
        for step in 1...12 {
            add(CGFloat(step) * 0.25, 0, to: &points)
        }
        // 0.25 to 0.75 are left out, 1 is kept; then 1.25 to 1.75 are less than a point from it,
        // and 2 is kept; and so on.
        #expect(points.map(\.x) == [0, 1, 2, 3])
    }

    @Test("a point outside the image is put on its edge before it is kept")
    func clamped() {
        var points: [CGPoint] = []
        add(-30, 500, to: &points)
        #expect(points == [point(0, 60)])
        add(130, 500, to: &points)
        #expect(points == [point(0, 60), point(100, 60)])
    }

    @Test("a point that is clamped onto the last one is not a new one")
    func clampedOntoTheLast() {
        var points: [CGPoint] = []
        add(100, 30, to: &points)
        add(250, 30, to: &points)
        add(900, 31, to: &points, isLast: true)
        // The last two are the same place after clamping to (100, 30) and (100, 31): the first
        // is the same as the point before, the second is not.
        #expect(points == [point(100, 30), point(100, 31)])
    }

    @Test("where the mouse is let go the stroke ends, however near, unless it is the same place")
    func lastPoint() {
        var points = [point(10, 10)]
        add(10.3, 10, to: &points, isLast: true)
        #expect(points == [point(10, 10), point(10.3, 10)])

        var same = [point(10, 10)]
        add(10, 10, to: &same, isLast: true)
        #expect(same == [point(10, 10)])
    }

    @Test("the last point is kept as the first, when it is the only one")
    func lastOfOne() {
        var points: [CGPoint] = []
        add(40, 40, to: &points, isLast: true)
        #expect(points == [point(40, 40)])
    }
}
