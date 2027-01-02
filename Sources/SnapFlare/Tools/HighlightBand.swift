import CoreGraphics

/// The band of ink a highlighter paints (F-005, M12.7). Everything is in image points, and this is
/// the one place that knows how wide the band is, where its edges are and what the mouse hits:
/// the renderer, the geometry of an annotation and the cursor all read it, so what is drawn and
/// what can be taken hold of never drift apart.
///
/// The tip is a chisel. The ends are flat, square to the way the mouse went, so a band stops where
/// the drag stopped instead of reaching half its width beyond it; where two segments meet the join
/// is round, which fills the outside of the turn.
enum HighlightBand {
    /// How much the second pass of the ink lifts what is under the band (see `Renderer`). It is
    /// what makes the band visible on a dark screenshot without washing out dark writing on a
    /// light one. A starting number, to be looked at on real pictures.
    static let liftOpacity: CGFloat = 0.18

    /// The longest the footprint of the tip is drawn along the stroke, in points of the screen:
    /// the band is as wide as it is, but the tip itself is a short mark.
    static let tipLength: CGFloat = 8

    /// The line through the points, smoothed as every stroke of the app is.
    static func path(through points: [CGPoint]) -> CGPath {
        StrokePath.path(through: points)
    }

    /// The area the band covers, as a path to clip to.
    static func outline(of points: [CGPoint], width: CGFloat) -> CGPath {
        path(through: points).copy(
            strokingWithWidth: width, lineCap: .butt, lineJoin: .round, miterLimit: 10)
    }

    /// How far `point` is from the band, 0 on it: the least of the distances to the rectangle of
    /// each segment and to the circle of each join.
    static func distance(from point: CGPoint, to points: [CGPoint], width: CGFloat) -> CGFloat {
        let half = width / 2
        guard let first = points.first else { return .infinity }
        guard points.count > 1 else {
            return max(0, Plane.distance(from: point, to: first) - half)
        }
        var nearest = CGFloat.infinity
        for index in 0..<(points.count - 1) {
            nearest = min(
                nearest,
                distance(from: point, from: points[index], to: points[index + 1], half: half))
        }
        for joint in points.dropFirst().dropLast() {
            nearest = min(nearest, max(0, Plane.distance(from: point, to: joint) - half))
        }
        return nearest
    }

    /// The size of the mark the cursor shows before a press: as tall as the band, and no longer
    /// along the stroke than the tip is.
    static func footprint(width: CGFloat) -> CGSize {
        CGSize(width: min(tipLength, width), height: width)
    }

    /// The distance to one segment's rectangle: how far along the segment the point is past either
    /// end, and how far across it is past either edge, together.
    private static func distance(
        from point: CGPoint, from start: CGPoint, to end: CGPoint, half: CGFloat
    ) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return max(0, Plane.distance(from: point, to: start) - half) }
        let ux = dx / length
        let uy = dy / length
        let vx = point.x - start.x
        let vy = point.y - start.y
        let along = vx * ux + vy * uy
        let across = abs(vy * ux - vx * uy)
        let beyond = max(0, max(-along, along - length))
        let outside = max(0, across - half)
        return hypot(beyond, outside)
    }
}
