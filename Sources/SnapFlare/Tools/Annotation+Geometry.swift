import CoreGraphics

/// Where an annotation is, what the mouse hits and what it can take hold of. Everything is in
/// image points.
extension Annotation {
    /// The width of the line, or of the brush of a mosaic, in image points. A spotlight has no
    /// line, whatever the style says: it is a hole in the dim, and the edge of the hole is all
    /// there is of it.
    var lineWidth: CGFloat {
        kind == .spotlight ? 0 : style.width.points(for: kind)
    }

    /// The box through the two points: the shape of a rectangle, of an ellipse and of a
    /// spotlight, and the box around the line of an arrow or a line, and the box of a text with
    /// the room round its words. For a stroke it is the box around all its points.
    var box: CGRect {
        if kind.isStroke, let first = points.first {
            var minX = first.x
            var maxX = first.x
            var minY = first.y
            var maxY = first.y
            for point in points {
                minX = min(minX, point.x)
                maxX = max(maxX, point.x)
                minY = min(minY, point.y)
                maxY = max(maxY, point.y)
            }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        return CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// The head of an arrow; nil for the other kinds, and for an arrow of no length.
    var arrowHead: ArrowHead? {
        guard kind == .arrow else { return nil }
        return ArrowHead(from: start, to: end, lineWidth: lineWidth)
    }

    /// The smallest rectangle around all that is painted of the annotation: the line with half its
    /// width to each side and, for an arrow, the corners of the head, which stick out beyond the
    /// line. The outline of a selection is drawn around it. A text has no line: it is its box,
    /// which has the room for the background and for the letters that reach out. A region has no
    /// line either: it is its box. So has a spotlight, and the dim of a spotlight, which is all
    /// of the picture, is not counted in: the box is where the hole is.
    var paintedBounds: CGRect {
        if kind == .text || kind == .region { return box }
        let half = lineWidth / 2
        guard let head = arrowHead else { return box.insetBy(dx: -half, dy: -half) }
        let xs = [start.x, head.tip.x, head.first.x, head.second.x]
        let ys = [start.y, head.tip.y, head.first.y, head.second.y]
        let minX = xs.min() ?? start.x
        let minY = ys.min() ?? start.y
        return CGRect(
            x: minX - half, y: minY - half,
            width: (xs.max() ?? minX) - minX + 2 * half,
            height: (ys.max() ?? minY) - minY + 2 * half)
    }

    // MARK: Hitting

    /// How far `point` is from what is painted of the annotation, 0 on it. For an outline that is
    /// the line, half its width to each side of the edge; for a filled shape, the inside as well;
    /// for a stroke, the path with half its width to each side; for a text and a region, its box.
    /// For a spotlight it is the edge of its box and nothing else: the inside would cover what is
    /// under it, and the dim is all the rest of the picture.
    ///
    /// The distance to an ellipse is a first-order estimate that is closest to the truth near the
    /// edge, where the mouse is when it hits.
    func distance(to point: CGPoint) -> CGFloat {
        let half = lineWidth / 2
        switch kind {
        case .arrow:
            guard let head = arrowHead else {
                return max(0, Plane.distance(from: point, to: start) - half)
            }
            let line = Plane.distance(from: point, toSegmentFrom: start, to: head.base)
            let triangle = Plane.distance(
                from: point, toTriangle: head.tip, head.first, head.second)
            return max(0, min(line - half, triangle))
        case .line:
            return max(0, Plane.distance(from: point, toSegmentFrom: start, to: end) - half)
        case .rectangle:
            return painted(signedDistance: Plane.signedDistance(from: point, toRectangle: box))
        case .ellipse:
            return painted(signedDistance: Plane.signedDistance(from: point, toEllipseIn: box))
        case .pen, .mosaic:
            return max(0, Plane.distance(from: point, toPolyline: points) - half)
        case .text, .region:
            return max(0, Plane.signedDistance(from: point, toRectangle: box))
        case .spotlight:
            return abs(Plane.signedDistance(from: point, toRectangle: box))
        }
    }

    /// Whether `point` is on the annotation, give or take `tolerance`: the reach of the mouse,
    /// which is a few points of the screen and so fewer points of the image when zoomed in.
    func isHit(at point: CGPoint, tolerance: CGFloat) -> Bool {
        distance(to: point) <= tolerance
    }

    private func painted(signedDistance signed: CGFloat) -> CGFloat {
        let half = lineWidth / 2
        return style.isFilled ? max(0, signed - half) : max(0, abs(signed) - half)
    }

    // MARK: Handles

    /// The handles of the annotation and where they are. When two are at the same distance from
    /// the mouse the first wins: the corners before the middles of the edges, and the tip before
    /// the start of an arrow. A line has the two ends. A stroke has none, and a text has none; a
    /// region and a spotlight have the eight of a rectangle.
    var handlePositions: [(handle: AnnotationHandle, position: CGPoint)] {
        switch kind {
        case .arrow, .line:
            return [(.end, end), (.start, start)]
        case .rectangle, .ellipse, .region, .spotlight:
            let box = box
            return [
                (.topLeft, CGPoint(x: box.minX, y: box.minY)),
                (.topRight, CGPoint(x: box.maxX, y: box.minY)),
                (.bottomRight, CGPoint(x: box.maxX, y: box.maxY)),
                (.bottomLeft, CGPoint(x: box.minX, y: box.maxY)),
                (.top, CGPoint(x: box.midX, y: box.minY)),
                (.right, CGPoint(x: box.maxX, y: box.midY)),
                (.bottom, CGPoint(x: box.midX, y: box.maxY)),
                (.left, CGPoint(x: box.minX, y: box.midY)),
            ]
        case .pen, .mosaic, .text:
            return []
        }
    }

    /// The handle within `radius` of `point`, the nearest one when there are several.
    func handle(at point: CGPoint, radius: CGFloat) -> AnnotationHandle? {
        var nearest: (handle: AnnotationHandle, distance: CGFloat)?
        for (handle, position) in handlePositions {
            let distance = hypot(point.x - position.x, point.y - position.y)
            guard distance <= radius else { continue }
            if let current = nearest, current.distance <= distance { continue }
            nearest = (handle, distance)
        }
        return nearest?.handle
    }
}

/// Distances in the plane. A negative distance is inside.
private enum Plane {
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
}
