import CoreGraphics

/// The figure of an arrow (M11.12, F-005): its shaft and its head for either style, worked out in
/// one place so that what is drawn, what the mouse hits and the box it has cannot disagree.
///
/// Everything is in image points. The shaft is always an `ArrowCurve`: a straight arrow is one
/// whose control point is on the line between its ends, so one path serves both. A stroked arrow
/// strokes its shaft and fills its triangle; a tapered one is filled whole, band and head as one
/// closed outline.
struct ArrowFigure: Sendable, Equatable {
    let style: ArrowStyle
    /// The whole curve of the arrow, from tail to tip: what the box of a stroked arrow is made of.
    let curve: ArrowCurve
    /// The shaft: the curve up to where the head begins.
    let shaft: ArrowCurve
    /// The head as a closed polygon: three points for a stroked arrow, five for a tapered one,
    /// whose back is cut in towards the tip. The tapered ones are tip, back left, neck left, neck
    /// right, back right.
    let head: [CGPoint]
    /// Half the width of the shaft at its tail and at its neck; equal for a stroked arrow, and
    /// growing between them for a tapered one.
    let tailHalf: CGFloat
    let neckHalf: CGFloat

    /// The numbers of the tapered style (M11.12). The proportions are the reference
    /// implementation's, worked out for the three widths this app has.
    struct Taper: Sendable, Equatable {
        let headLength: CGFloat
        let headWidth: CGFloat
        let neckHalf: CGFloat
        let tailHalf: CGFloat

        /// How far the middle of the back is cut in towards the tip.
        var indent: CGFloat { headLength * Self.indentRatio }
        /// How far from the tip the shaft stops: the plane the neck stands on.
        var neckDistance: CGFloat { headLength - indent }

        /// The numbers for a line of `lineWidth`, made smaller together when the arrow is shorter
        /// than the head would be, so a short arrow is a small arrow and not a head with a thread.
        static func metrics(lineWidth: CGFloat, span: CGFloat) -> Taper {
            let full = Taper(
                headLength: max(leastHead, headLengthPerWidth * lineWidth),
                headWidth: max(leastHead, headWidthPerWidth * lineWidth),
                neckHalf: max(leastNeckHalf, neckHalfPerWidth * lineWidth),
                tailHalf: max(leastTailHalf, tailHalfPerWidth * lineWidth))
            guard span > 0, span < full.headLength else { return full }
            let share = span / full.headLength
            return Taper(
                headLength: full.headLength * share, headWidth: full.headWidth * share,
                neckHalf: full.neckHalf * share, tailHalf: full.tailHalf * share)
        }

        static let headLengthPerWidth: CGFloat = 6.5
        static let headWidthPerWidth: CGFloat = 7.5
        static let neckHalfPerWidth: CGFloat = 1.4
        static let tailHalfPerWidth: CGFloat = 0.25
        static let leastHead: CGFloat = 22
        static let leastNeckHalf: CGFloat = 3
        static let leastTailHalf: CGFloat = 0.5
        static let indentRatio: CGFloat = 0.14
    }

    /// How far the polyline the figure is measured against may be from the curve, in image points.
    /// A twentieth of a point is far below both the reach of the mouse and a pixel.
    static let sampleTolerance: CGFloat = 0.05

    /// The figure of an arrow from `start` to `end`, bending towards `control` when there is one,
    /// or nil when the two ends are the same point and it has no direction.
    init?(
        start: CGPoint, control: CGPoint?, end: CGPoint, lineWidth: CGFloat, style: ArrowStyle
    ) {
        guard start != end else { return nil }
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let curve = ArrowCurve(start: start, control: control ?? middle, end: end)
        self.style = style
        self.curve = curve

        switch style {
        case .stroked:
            let length = ArrowHead.baseLength + ArrowHead.lengthPerWidth * lineWidth
            let trim = curve.trimmed(fromTip: length)
            guard let head = ArrowHead(from: trim.base, to: end, lineWidth: lineWidth) else {
                return nil
            }
            self.shaft = trim.shaft
            self.head = [head.tip, head.first, head.second]
            self.tailHalf = lineWidth / 2
            self.neckHalf = lineWidth / 2
        case .tapered:
            let span = hypot(end.x - start.x, end.y - start.y)
            let taper = Taper.metrics(lineWidth: lineWidth, span: span)
            let trim = curve.trimmed(fromTip: taper.neckDistance)
            // The head points the way the curve arrives; its back is on the same axis.
            let axis =
                Self.unit(from: trim.base, to: end) ?? Self.unit(from: start, to: end)
                ?? CGPoint(x: 1, y: 0)
            let normal = CGPoint(x: -axis.y, y: axis.x)
            let neck = trim.base
            let back = Self.moved(end, by: axis, times: -taper.headLength)
            // The neck stands across the shaft where it ends, not across the axis of the head:
            // that is the plane the band ends on, so the two meet exactly (M11.12).
            let neckNormal = Self.across(trim.shaft, at: 1)
            self.shaft = trim.shaft
            self.head = [
                end,
                Self.moved(back, by: normal, times: taper.headWidth / 2),
                Self.moved(neck, by: neckNormal, times: taper.neckHalf),
                Self.moved(neck, by: neckNormal, times: -taper.neckHalf),
                Self.moved(back, by: normal, times: -taper.headWidth / 2),
            ]
            self.tailHalf = taper.tailHalf
            self.neckHalf = taper.neckHalf
        }
    }

    /// The width to stroke the shaft with; nothing for a tapered arrow, which is filled.
    var strokeWidth: CGFloat { style == .stroked ? tailHalf * 2 : 0 }

    /// Half the width of the shaft at `parameter` of it: 0 at the tail, 1 at the neck.
    func halfWidth(at parameter: CGFloat) -> CGFloat {
        tailHalf + (neckHalf - tailHalf) * parameter
    }

    /// The shaft as a path to stroke.
    var shaftPath: CGPath {
        let path = CGMutablePath()
        path.move(to: shaft.start)
        path.addQuadCurve(to: shaft.end, control: shaft.control)
        return path
    }

    /// The head as a path to fill.
    var headPath: CGPath { Self.path(through: head) }

    /// The whole arrow as one path to fill: the band and the head together. A tapered arrow is
    /// drawn with this and nothing else.
    var fillPath: CGPath { Self.path(through: outline) }

    /// The outline of the whole arrow: the left of the band from tail to neck, round the head, and
    /// the right of the band back to the tail. The band ends where the neck of the head is, so the
    /// two are one shape without a seam.
    var outline: [CGPoint] {
        let steps = samples
        let left = steps.map {
            Self.moved($0.point, by: normal(at: $0.parameter), times: halfWidth(at: $0.parameter))
        }
        let right = steps.reversed().map {
            Self.moved($0.point, by: normal(at: $0.parameter), times: -halfWidth(at: $0.parameter))
        }
        // The head is tip, back left, neck left, neck right, back right; the band already ends at
        // the two neck points, so what goes between is back left, tip, back right.
        return left + [head[1], head[0], head[4]] + right
    }

    /// The smallest rectangle around what is painted. A stroked arrow has half its line to each
    /// side of the curve and its head; a tapered one is its outline, which already has the width.
    var bounds: CGRect {
        switch style {
        case .stroked:
            return curve.bounds.union(Self.box(of: head)).insetBy(dx: -tailHalf, dy: -tailHalf)
        case .tapered:
            return Self.box(of: outline)
        }
    }

    /// How far `point` is from what is painted, 0 on it. A stroked arrow is its shaft with half the
    /// line to each side and its head; a tapered one is its outline, notch and all.
    func distance(to point: CGPoint) -> CGFloat {
        switch style {
        case .stroked:
            let line = Plane.distance(from: point, toPolyline: samples.map(\.point)) - tailHalf
            return max(0, min(line, Plane.distance(from: point, toPolygon: head)))
        case .tapered:
            return Plane.distance(from: point, toPolygon: outline)
        }
    }

    /// The shaft as points with where they are along it, for the band and for the hit.
    private var samples: [(point: CGPoint, parameter: CGFloat)] {
        let pieces = shaft.pieces(tolerance: Self.sampleTolerance)
        return (0...pieces).map {
            let t = CGFloat($0) / CGFloat(pieces)
            return (point: shaft.point(at: t), parameter: t)
        }
    }

    /// Which way is across the shaft at `parameter`.
    private func normal(at parameter: CGFloat) -> CGPoint {
        Self.across(shaft, at: parameter)
    }

    /// Which way is across `curve` at `parameter`: the normal of its tangent, or of its chord when
    /// the tangent has no length. The band and the neck of the head both use this, so they meet.
    private static func across(_ curve: ArrowCurve, at parameter: CGFloat) -> CGPoint {
        let tangent = curve.tangent(at: parameter)
        let length = hypot(tangent.x, tangent.y)
        guard length > 0 else {
            let axis = unit(from: curve.start, to: curve.end) ?? CGPoint(x: 1, y: 0)
            return CGPoint(x: -axis.y, y: axis.x)
        }
        return CGPoint(x: -tangent.y / length, y: tangent.x / length)
    }

    private static func path(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    private static func box(of points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .null }
        var box = CGRect(origin: first, size: .zero)
        for point in points.dropFirst() {
            box = box.union(CGRect(origin: point, size: .zero))
        }
        return box
    }

    private static func moved(_ point: CGPoint, by vector: CGPoint, times scale: CGFloat) -> CGPoint
    {
        CGPoint(x: point.x + vector.x * scale, y: point.y + vector.y * scale)
    }

    private static func unit(from start: CGPoint, to end: CGPoint) -> CGPoint? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return nil }
        return CGPoint(x: dx / length, y: dy / length)
    }
}

extension Annotation {
    /// The figure of this arrow: shaft, head, paths, box and hit in one (M11.12). Nil for every
    /// other kind, and for an arrow whose ends are the same point.
    var arrowFigure: ArrowFigure? {
        switch kind {
        case .arrow:
            return ArrowFigure(
                start: start, control: bend, end: end, lineWidth: lineWidth, style: style.arrowStyle
            )
        case .step:
            // A step marker's arrow is the tapered one (M12.3, 他 2026-12-31 定), at the shaft
            // width its diameter gives. With no arrow (the ends meet) the figure is nil.
            return ArrowFigure(
                start: start, control: bend, end: end, lineWidth: lineWidth, style: .tapered)
        default:
            return nil
        }
    }
}
