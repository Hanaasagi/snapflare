import CoreGraphics

/// Distances in the plane, in image points (F-005). A negative distance is inside. What is hit
/// asks these: the shapes of `Annotation` and the figure of an arrow (`ArrowFigure`) alike, so
/// that a line, a curve and a polygon are measured the same way everywhere.
/// Distances in the plane. A negative distance is inside.
enum Plane {
    static func distance(from point: CGPoint, to other: CGPoint) -> CGFloat {
        hypot(point.x - other.x, point.y - other.y)
    }

    static func distance(
        from point: CGPoint, toSegmentFrom start: CGPoint, to end: CGPoint
    ) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return distance(from: point, to: start) }
        // How far along the segment the point is closest to it, kept on the segment.
        let along = ((point.x - start.x) * dx + (point.y - start.y) * dy) / lengthSquared
        let t = min(max(along, 0), 1)
        return distance(from: point, to: CGPoint(x: start.x + t * dx, y: start.y + t * dy))
    }

    /// The distance to the nearest of the segments between the points, one after the other;
    /// infinite when there are no points, so that nothing is hit.
    static func distance(from point: CGPoint, toPolyline points: [CGPoint]) -> CGFloat {
        guard var previous = points.first else { return .infinity }
        var nearest = distance(from: point, to: previous)
        for next in points.dropFirst() {
            nearest = min(nearest, distance(from: point, toSegmentFrom: previous, to: next))
            previous = next
        }
        return nearest
    }

    /// 0 inside the triangle, the distance to its nearest edge outside.
    static func distance(
        from point: CGPoint, toTriangle a: CGPoint, _ b: CGPoint, _ c: CGPoint
    ) -> CGFloat {
        let first = side(point, a, b)
        let second = side(point, b, c)
        let third = side(point, c, a)
        let hasNegative = first < 0 || second < 0 || third < 0
        let hasPositive = first > 0 || second > 0 || third > 0
        if !(hasNegative && hasPositive) { return 0 }
        return min(
            distance(from: point, toSegmentFrom: a, to: b),
            distance(from: point, toSegmentFrom: b, to: c),
            distance(from: point, toSegmentFrom: c, to: a))
    }

    /// Which side of the line from `q` to `r` the point `p` is on.
    private static func side(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat {
        (p.x - r.x) * (q.y - r.y) - (q.x - r.x) * (p.y - r.y)
    }

    /// Negative inside the rectangle (how far from the nearest edge), positive outside.
    static func signedDistance(from point: CGPoint, toRectangle rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, point.y - rect.maxY)
        if dx <= 0 && dy <= 0 { return max(dx, dy) }
        return hypot(max(dx, 0), max(dy, 0))
    }

    /// The same for the ellipse inside `box`: f ÷ |∇f| for f = (x/a)² + (y/b)² − 1, which is the
    /// distance to the edge to first order. Inside it is not more than the radius of the
    /// largest circle that fits, so the middle of a flat ellipse is not "far" from its edge.
    static func signedDistance(from point: CGPoint, toEllipseIn box: CGRect) -> CGFloat {
        let a = box.width / 2
        let b = box.height / 2
        guard a > 0, b > 0 else { return signedDistance(from: point, toRectangle: box) }
        let x = point.x - box.midX
        let y = point.y - box.midY
        let f = (x * x) / (a * a) + (y * y) / (b * b) - 1
        let gradient = hypot(2 * x / (a * a), 2 * y / (b * b))
        let deepest = -min(a, b)
        guard gradient > 1e-9 else { return deepest }
        return max(f / gradient, deepest)
    }

    /// 0 inside the polygon, the distance to its nearest edge outside. The polygon is closed by
    /// joining its last point to its first; it may be concave, and the inside is decided by the
    /// even-odd rule, which is what a shape with a notch in it needs.
    static func distance(from point: CGPoint, toPolygon polygon: [CGPoint]) -> CGFloat {
        guard polygon.count > 2 else {
            return distance(from: point, toPolyline: polygon)
        }
        var inside = false
        var previous = polygon[polygon.count - 1]
        for current in polygon {
            if (current.y > point.y) != (previous.y > point.y) {
                let along = (point.y - current.y) / (previous.y - current.y)
                if point.x < current.x + along * (previous.x - current.x) { inside.toggle() }
            }
            previous = current
        }
        if inside { return 0 }
        return distance(from: point, toPolyline: polygon + [polygon[0]])
    }
}
