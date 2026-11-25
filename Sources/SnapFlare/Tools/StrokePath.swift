import CoreGraphics

/// The line of a pen, and the track of a mosaic brush, through the points the mouse went by
/// (F-005). Everything is in image points.
enum StrokePath {
    /// The line through `points`, smoothed: it runs through the middle of each two points that
    /// are next to each other, and bends round the points between them (a quadratic curve with
    /// the point as its control point), so there are no corners where the mouse event came
    /// slowly. It starts at the first point and ends at the last, with a straight bit to each,
    /// and is a straight line when there are only two.
    static func path(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            // Two points, or one: a dot, when it is stroked with a round end.
            path.addLine(to: points[points.count - 1])
            return path
        }

        path.addLine(to: middle(points[0], points[1]))
        for index in 1..<(points.count - 1) {
            path.addQuadCurve(
                to: middle(points[index], points[index + 1]), control: points[index])
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    /// The shape a round brush `width` wide paints along `points`: the line with round ends and
    /// round corners, as an area to clip to. Where the line crosses itself the area has no hole,
    /// because a clip fills by the non-zero rule.
    static func outline(of points: [CGPoint], width: CGFloat) -> CGPath {
        path(through: points).copy(
            strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
    }

    private static func middle(_ first: CGPoint, _ second: CGPoint) -> CGPoint {
        CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2)
    }
}
