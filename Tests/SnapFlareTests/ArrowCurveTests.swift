import CoreGraphics
import Testing

@testable import SnapFlare

/// The curve of an arrow (M11.11, F-005): a quadratic Bézier towards an off-curve control point.
/// The arc bulges half as far as the handle is dragged, the curve is nowhere outside the box of
/// its own painting, and the shaft stops exactly where the head begins.
@Suite("ArrowCurve")
struct ArrowCurveTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func curve(
        from start: CGPoint = CGPoint(x: 0, y: 0), control: CGPoint,
        to end: CGPoint = CGPoint(x: 200, y: 0)
    ) -> ArrowCurve {
        ArrowCurve(start: start, control: control, end: end)
    }

    private func near(_ a: CGPoint, _ b: CGPoint, _ slack: CGFloat = 1e-9) -> Bool {
        abs(a.x - b.x) <= slack && abs(a.y - b.y) <= slack
    }

    /// How far `p` is from the nearest piece of a polyline.
    private func distance(_ p: CGPoint, to polyline: [CGPoint]) -> CGFloat {
        guard var previous = polyline.first else { return .infinity }
        var nearest = hypot(p.x - previous.x, p.y - previous.y)
        for next in polyline.dropFirst() {
            let dx = next.x - previous.x
            let dy = next.y - previous.y
            let squared = dx * dx + dy * dy
            let along =
                squared > 0
                ? min(max(((p.x - previous.x) * dx + (p.y - previous.y) * dy) / squared, 0), 1) : 0
            let foot = CGPoint(x: previous.x + along * dx, y: previous.y + along * dy)
            nearest = min(nearest, hypot(p.x - foot.x, p.y - foot.y))
            previous = next
        }
        return nearest
    }

    @Test("the ends are the ends, and the middle is halfway to the control point")
    func middle() {
        let c = curve(control: point(100, 120))
        #expect(near(c.point(at: 0), point(0, 0)))
        #expect(near(c.point(at: 1), point(200, 0)))
        #expect(near(c.chordMiddle, point(100, 0)))
        // Half of the way from the middle of the chord to the handle, not all the way.
        #expect(near(c.point(at: 0.5), point(100, 60)))
        let wild = curve(control: point(100, 240))
        #expect(near(wild.point(at: 0.5), point(100, 120)))
    }

    @Test("the direction at the tip comes from the control point, not from the chord")
    func tangent() {
        let c = curve(control: point(100, 120))
        let atTip = c.tangent(at: 1)
        #expect(near(atTip, point(200, -240)))
        let atStart = c.tangent(at: 0)
        #expect(near(atStart, point(200, 240)))
    }

    @Test("the box is the curve's own, not the box of the three points")
    func bounds() {
        let c = curve(control: point(100, 120))
        let box = c.bounds
        #expect(near(box.origin, point(0, 0)))
        #expect(near(point(box.maxX, box.maxY), point(200, 60)))
        // The control point is at 120, the curve reaches only 60.
        #expect(box.maxY < c.control.y)

        // A handle beyond the tip: the curve does go past it, and the box says so.
        let over = curve(control: point(400, 0)).bounds
        #expect(abs(over.maxX - 800.0 / 3) < 1e-9)
        #expect(over.minX == 0)
    }

    @Test("a curve that does not bend has the box of its two ends")
    func straightBounds() {
        let c = curve(control: point(100, 0))
        #expect(near(c.bounds.origin, point(0, 0)))
        #expect(near(point(c.bounds.maxX, c.bounds.maxY), point(200, 0)))
    }

    @Test("the polyline is nowhere further from the curve than the tolerance asks")
    func flattening() {
        for control in [point(100, 40), point(100, 240), point(160, 200), point(200, 120)] {
            let c = curve(control: control)
            for tolerance in [CGFloat(0.25), 0.5, 2] {
                let polyline = c.flattened(tolerance: tolerance)
                #expect(polyline.first == c.start)
                #expect(polyline.last == c.end)
                for step in 0...400 {
                    let p = c.point(at: CGFloat(step) / 400)
                    #expect(distance(p, to: polyline) <= tolerance + 1e-9)
                }
            }
        }
    }

    @Test("a wilder curve takes more pieces, at most 64, and a straight one takes two")
    func pieces() {
        let tame = curve(control: point(100, 40))
        let wild = curve(control: point(100, 4000))
        #expect(wild.pieces(tolerance: 0.25) > tame.pieces(tolerance: 0.25))
        #expect(wild.pieces(tolerance: 0.25) <= 64)
        #expect(curve(control: point(100, 1e9)).pieces(tolerance: 0.25) == 64)
        #expect(tame.pieces(tolerance: 4) < tame.pieces(tolerance: 0.25))
        #expect(curve(control: point(100, 0)).pieces(tolerance: 0.25) == 2)
        #expect(tame.pieces(tolerance: 0) == 2)
        #expect(tame.pieces(tolerance: -1) == 2)
        #expect(tame.flattened(tolerance: 0).count == 3)
    }

    @Test("the shaft stops where the head begins: the base is exactly on the curve")
    func trim() throws {
        for control in [point(100, 40), point(100, 120), point(100, 240), point(200, 120)] {
            let c = curve(control: control)
            let trimmed = c.trimmed(fromTip: 22)
            // The base is 22 from the tip, in a straight line.
            #expect(abs(hypot(trimmed.base.x - 200, trimmed.base.y) - 22) < 0.01)
            // The shaft ends there and starts where the arrow starts.
            #expect(near(trimmed.shaft.end, trimmed.base, 1e-6))
            #expect(near(trimmed.shaft.start, c.start))
            // The head made from it has its back exactly there: no gap, no overlap.
            let head = try #require(ArrowHead(from: trimmed.base, to: c.end, lineWidth: 4))
            #expect(near(head.base, trimmed.base, 1e-6))
            #expect(head.tip == c.end)
        }
    }

    @Test("an arrow whose whole curve is shorter than its head is all head")
    func trimShort() {
        let c = ArrowCurve(start: point(0, 0), control: point(5, 3), end: point(10, 0))
        let trimmed = c.trimmed(fromTip: 22)
        #expect(trimmed.base == c.start)
        #expect(near(trimmed.shaft.end, c.start))
        #expect(near(trimmed.shaft.control, c.start))
        // No distance asked for is the whole curve.
        #expect(c.trimmed(fromTip: 0).shaft == c)
        #expect(c.trimmed(fromTip: 0).base == c.end)
    }

    @Test("the front of a curve is a curve of its own through the same points")
    func prefix() {
        let c = curve(control: point(100, 120))
        let half = c.prefix(to: 0.5)
        #expect(near(half.start, c.start))
        #expect(near(half.end, c.point(at: 0.5)))
        #expect(near(half.point(at: 0.5), c.point(at: 0.25), 1e-9))
        #expect(near(c.prefix(to: 1).end, c.end))
        #expect(near(c.prefix(to: 1).control, c.control))
        let none = c.prefix(to: 0)
        #expect(near(none.end, c.start))
        #expect(near(none.control, c.start))
    }

    @Test("a point in the frame of the chord comes back to the same point")
    func chordFrame() throws {
        let start = point(20, 30)
        let end = point(140, 90)
        for p in [point(80, 60), point(0, 200), point(200, -40)] {
            let frame = try #require(ArrowCurve.relative(of: p, from: start, to: end))
            let back = ArrowCurve.point(
                from: start, to: end, along: frame.along, across: frame.across)
            #expect(near(back, p, 1e-9))
        }
        let middle = try #require(
            ArrowCurve.relative(of: point(80, 60), from: start, to: end))
        #expect(abs(middle.along - 0.5) < 1e-12)
        #expect(abs(middle.across) < 1e-12)
        // Beyond the tip is more than one, before the start less than zero: not clamped here.
        let beyond = try #require(ArrowCurve.relative(of: point(260, 150), from: start, to: end))
        #expect(beyond.along > 1)
        #expect(ArrowCurve.relative(of: p0, from: start, to: start) == nil)
    }

    private let p0 = CGPoint(x: 1, y: 1)

    @Test("only an arrow has a curve, and only when it bends")
    func annotationCurve() {
        let style = AnnotationStyle()
        var arrow = Annotation(
            id: 1, kind: .arrow, start: point(0, 0), end: point(200, 0), style: style)
        #expect(arrow.curve == nil)
        arrow.bend = point(100, 120)
        #expect(
            arrow.curve
                == ArrowCurve(start: point(0, 0), control: point(100, 120), end: point(200, 0)))

        // A line is straight whatever the field holds (M11.11: only the arrow bends).
        var line = Annotation(
            id: 2, kind: .line, start: point(0, 0), end: point(200, 0), style: style)
        line.bend = point(100, 120)
        #expect(line.curve == nil)

        // An arrow of no length has no direction, so no curve either.
        var dot = Annotation(
            id: 3, kind: .arrow, start: point(5, 5), end: point(5, 5), style: style)
        dot.bend = point(10, 20)
        #expect(dot.curve == nil)
    }
}
