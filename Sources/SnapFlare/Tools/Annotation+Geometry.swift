import CoreGraphics

/// Where an annotation is, what the mouse hits and what it can take hold of. Everything is in
/// image points.
extension Annotation {
    /// The width of the line, or of the brush of a mosaic, in image points. A spotlight has no
    /// line, whatever the style says: it is a hole in the dim, and the edge of the hole is all
    /// there is of it.
    var lineWidth: CGFloat {
        switch kind {
        case .spotlight: 0
        // A step marker's line is its arrow's shaft, not the diameter the width stands for.
        case .step: StepCounter.shaftWidth(diameter: style.stepSize.diameter)
        // A highlighter's line is the width of its band, not the width of a line (M12.7).
        case .highlight: style.highlightWidth.height
        default: style.width.points(for: kind)
        }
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
        // A step marker is its circle and, when it has one, its arrow (M12.3).
        if kind == .step {
            let badge = StepCounter.box(center: start, size: style.stepSize)
            guard start != end else { return badge }
            // A straight arrow has no curve; its box is the line between the ends, as an arrow's is.
            let arrow =
                curve?.bounds
                ?? CGRect(
                    x: min(start.x, end.x), y: min(start.y, end.y),
                    width: abs(end.x - start.x), height: abs(end.y - start.y))
            return badge.union(arrow)
        }
        // A bent arrow is as large as its curve, which reaches beyond the line between its ends
        // (M11.11). The control point is not in it: the curve goes only halfway towards it.
        if let curve { return curve.bounds }
        return CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// The smallest rectangle around all that is painted of the annotation: the line with half its
    /// width to each side and, for an arrow, the corners of the head, which stick out beyond the
    /// line. A text includes its box and any visible tail, though its selection frame only
    /// surrounds the box. A region has no
    /// line either: it is its box. So has a spotlight, and the dim of a spotlight, which is all
    /// of the picture, is not counted in: the box is where the hole is.
    var paintedBounds: CGRect {
        if kind == .text, let tail = calloutGeometry {
            return box.union(CGRect(origin: tail.triangle[1], size: .zero))
        }
        if kind == .text || kind == .region { return box }
        // A step marker is its circle and whatever its arrow paints (M12.3).
        if kind == .step {
            let badge = StepCounter.box(center: start, size: style.stepSize)
            if let figure = arrowFigure { return badge.union(figure.bounds) }
            return badge
        }
        // An arrow is whatever its figure paints, in either style (M11.12).
        if let figure = arrowFigure { return figure.bounds }
        let half = lineWidth / 2
        return box.insetBy(dx: -half, dy: -half)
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
            // The figure knows its own shape, in either style (M11.12).
            if let figure = arrowFigure { return figure.distance(to: point) }
            return max(0, Plane.distance(from: point, to: start) - half)
        case .line:
            return max(0, Plane.distance(from: point, toSegmentFrom: start, to: end) - half)
        case .rectangle:
            return painted(signedDistance: Plane.signedDistance(from: point, toRectangle: box))
        case .ellipse:
            return painted(signedDistance: Plane.signedDistance(from: point, toEllipseIn: box))
        case .pen, .mosaic:
            return max(0, Plane.distance(from: point, toPolyline: points) - half)
        case .highlight:
            // Flat ends and round joins: the band knows its own shape (M12.7).
            return HighlightBand.distance(from: point, to: points, width: lineWidth)
        case .text, .region:
            let body = max(0, Plane.signedDistance(from: point, toRectangle: box))
            guard let tail = calloutGeometry else { return body }
            return min(body, Plane.distance(from: point, toPolygon: tail.triangle))
        case .spotlight:
            return abs(Plane.signedDistance(from: point, toRectangle: box))
        case .step:
            // The circle is filled, so its inside hits too; the arrow is whatever it paints.
            let badge = max(
                0, Plane.distance(from: point, to: start) - StepCounter.radius(for: style.stepSize))
            if let figure = arrowFigure { return min(badge, figure.distance(to: point)) }
            return badge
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
}
