import CoreGraphics

/// The curve of an arrow (M11.11, F-005): a quadratic Bézier from `start` to `end` that bends
/// towards `control`. The curve does not go through the control point: its middle is halfway
/// between the middle of the chord and the control point, so the arc bulges half as far as the
/// handle is dragged. Everything is in image points, as `Annotation` is.
///
/// It is geometry and nothing else: no AppKit, no SwiftUI, no clock, no logs. What draws it is
/// `Renderer`, what takes hold of it is `ObjectChrome`, and the rules of dragging it are
/// `ArrowBending`.
struct ArrowCurve: Sendable, Equatable {
    let start: CGPoint
    let control: CGPoint
    let end: CGPoint

    /// The curve as a shaft that stops where the head begins, and the point it stops at.
    struct Trimmed: Sendable, Equatable {
        /// The part of the curve from its start to `base`; a curve of no length when the whole
        /// arrow is shorter than its head, which is then all head.
        let shaft: ArrowCurve
        /// The point on the curve where the shaft stops: the middle of the back of the head.
        let base: CGPoint
    }

    /// The middle of the straight line between the ends: where the handle of a straight arrow is
    /// drawn, and where the guide line of a bent one starts.
    var chordMiddle: CGPoint {
        CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }

    /// The point of the curve at `parameter`: 0 at the start, 1 at the tip.
    func point(at parameter: CGFloat) -> CGPoint {
        let t = parameter
        let u = 1 - t
        return CGPoint(
            x: u * u * start.x + 2 * t * u * control.x + t * t * end.x,
            y: u * u * start.y + 2 * t * u * control.y + t * t * end.y)
    }

    /// The direction the curve goes at `parameter`, not made into a unit vector. At the tip it is
    /// `end - control` twice over, which is where the head of an arrow takes its direction from.
    func tangent(at parameter: CGFloat) -> CGPoint {
        let t = parameter
        let u = 1 - t
        return CGPoint(
            x: 2 * (u * (control.x - start.x) + t * (end.x - control.x)),
            y: 2 * (u * (control.y - start.y) + t * (end.y - control.y)))
    }

    /// The smallest rectangle around the curve. The ends and, on each axis, the point where the
    /// derivative is zero if it is between them: not the box of the three points, which is larger
    /// than what is painted (the curve reaches only halfway to the control point).
    var bounds: CGRect {
        let xs = Self.extent(start.x, control.x, end.x)
        let ys = Self.extent(start.y, control.y, end.y)
        return CGRect(x: xs.low, y: ys.low, width: xs.high - xs.low, height: ys.high - ys.low)
    }

    /// The curve as a polyline that is nowhere further from it than `tolerance`. The number of
    /// pieces comes from the second derivative, which is constant for a quadratic: the greatest
    /// distance from a piece's chord is |start - 2 control + end| / (4 n²), so n is the square
    /// root of that over the tolerance. At most 64 pieces, so a wild curve costs no more than a
    /// tame one; a tolerance that is not a positive number gives two pieces.
    func flattened(tolerance: CGFloat) -> [CGPoint] {
        let pieces = pieces(tolerance: tolerance)
        return (0...pieces).map { point(at: CGFloat($0) / CGFloat(pieces)) }
    }

    /// How many pieces `flattened` cuts the curve into.
    func pieces(tolerance: CGFloat) -> Int {
        let second = hypot(
            start.x - 2 * control.x + end.x, start.y - 2 * control.y + end.y)
        guard second > 0, tolerance > 0, tolerance.isFinite, second.isFinite else { return 2 }
        let wanted = (second / (4 * tolerance)).squareRoot().rounded(.up)
        guard wanted.isFinite else { return 64 }
        return min(64, max(2, Int(wanted)))
    }

    /// The shaft of an arrow whose head is `distance` long, measured in a straight line from the
    /// tip: the curve stops at the point that far from the tip, walking back along it. The head is
    /// then `ArrowHead(from: base, to: end)`, whose own back is exactly this point, so the shaft
    /// and the head meet without a gap or an overlap.
    ///
    /// An arrow whose whole curve is nearer to the tip than `distance` is all head: the shaft has
    /// no length and the base is its start.
    func trimmed(fromTip distance: CGFloat) -> Trimmed {
        guard distance > 0 else { return Trimmed(shaft: self, base: end) }
        let samples = flattened(tolerance: 0.5)
        let pieces = samples.count - 1
        // Back from the tip to the first sample that is far enough from it.
        var index = pieces
        while index > 0, Self.distance(samples[index - 1], end) < distance { index -= 1 }
        guard index > 0 else { return Trimmed(shaft: prefix(to: 0), base: start) }

        // The crossing is between these two parameters: the lower one is far enough, the upper
        // one is not. Halving the interval forty times over leaves an error far below a pixel, so
        // the back of the head lands on this point and the shaft meets it without a seam.
        var low = CGFloat(index - 1) / CGFloat(pieces)
        var high = CGFloat(index) / CGFloat(pieces)
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if Self.distance(point(at: middle), end) >= distance {
                low = middle
            } else {
                high = middle
            }
        }
        return Trimmed(shaft: prefix(to: low), base: point(at: low))
    }

    /// The part of the curve from its start to `parameter`, as a curve of its own (de Casteljau).
    func prefix(to parameter: CGFloat) -> ArrowCurve {
        let a = Self.between(start, control, parameter)
        let b = Self.between(control, end, parameter)
        return ArrowCurve(start: start, control: a, end: Self.between(a, b, parameter))
    }

    /// Where `point` stands in the frame of the chord from `start` to `end`: how far along it, and
    /// how far to the side the normal (-dy, dx) points, both as a part of the length of the chord.
    /// Neither is clamped. Nil when the chord has no length and so no frame.
    ///
    /// The middle handle works in this frame: `across` is what letting go near the line measures,
    /// and ⇧ puts the handle back at `along` 0.5 with the same `across`, which is a symmetric arc.
    static func relative(
        of point: CGPoint, from start: CGPoint, to end: CGPoint
    ) -> (along: CGFloat, across: CGFloat)? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return nil }
        let vx = point.x - start.x
        let vy = point.y - start.y
        return (
            along: (vx * dx + vy * dy) / (length * length),
            across: (vy * dx - vx * dy) / (length * length)
        )
    }

    /// The point that `relative(of:from:to:)` gives back: `along` of the chord from `start`, and
    /// `across` of its length to the side of the normal.
    static func point(
        from start: CGPoint, to end: CGPoint, along: CGFloat, across: CGFloat
    ) -> CGPoint {
        let dx = end.x - start.x
        let dy = end.y - start.y
        return CGPoint(x: start.x + dx * along - dy * across, y: start.y + dy * along + dx * across)
    }

    /// The least and the greatest of one axis of the curve: the two ends, and the turning point
    /// if there is one between them.
    private static func extent(
        _ first: CGFloat, _ control: CGFloat, _ last: CGFloat
    ) -> (low: CGFloat, high: CGFloat) {
        let low = min(first, last)
        let high = max(first, last)
        let denominator = first - 2 * control + last
        guard denominator != 0 else { return (low, high) }
        let t = (first - control) / denominator
        guard t > 0, t < 1 else { return (low, high) }
        let u = 1 - t
        let value = u * u * first + 2 * t * u * control + t * t * last
        return (min(low, value), max(high, value))
    }

    private static func between(_ first: CGPoint, _ second: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: first.x + (second.x - first.x) * t, y: first.y + (second.y - first.y) * t)
    }

    private static func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }
}

extension Annotation {
    /// The curve of this annotation, or nil when it does not bend. **An arrow and a step marker
    /// bend** (M11.11, M12.3): a line, or anything else, is straight whatever `bend` holds, and
    /// this is the one place that rule is written. Ends that are the same point have no curve
    /// either: there is no direction for a head to point in (a step marker with no arrow).
    var curve: ArrowCurve? {
        guard kind == .arrow || kind == .step, let bend, start != end else { return nil }
        return ArrowCurve(start: start, control: bend, end: end)
    }
}
