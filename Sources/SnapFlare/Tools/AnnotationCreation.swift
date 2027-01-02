import CoreGraphics

/// What dragging with a drawing tool makes (F-005).
enum AnnotationCreation {
    /// A drag shorter than this, in image points, is a click: it makes nothing, so that the click
    /// that is meant to deselect does not leave a dot behind.
    static let minimumDrag: CGFloat = 3

    /// The eight directions an arrow snaps to with ⇧, going round from the right in the order the
    /// y axis turns: down is positive.
    private static let directions: [CGPoint] = {
        let s = 0.5.squareRoot()
        return [
            CGPoint(x: 1, y: 0), CGPoint(x: s, y: s), CGPoint(x: 0, y: 1), CGPoint(x: -s, y: s),
            CGPoint(x: -1, y: 0), CGPoint(x: -s, y: -s), CGPoint(x: 0, y: -1), CGPoint(x: s, y: -s),
        ]
    }()

    /// The annotation a drag from `start` to `end` makes, or nil while it is no more than a
    /// click. The same call draws the shape while the mouse is still down.
    ///
    /// - Parameters:
    ///   - constrained: ⇧ is held. An arrow or a line snaps to a multiple of 45°, and a
    ///     rectangle, an ellipse or a spotlight becomes a square or a circle.
    ///   - bounds: The image. Both points are kept inside it.
    /// - Returns: An arrow or a line keeps the two ends as dragged; a rectangle, an ellipse or a
    ///   spotlight comes back with `start` at the top left and `end` at the bottom right. A
    ///   stroke is not made from two points: see `stroke(id:kind:style:through:)`, so this is nil
    ///   for it. A text is made by typing, so this is nil for that too, and a region by the
    ///   automatic mosaic.
    static func make(
        id: Annotation.ID, kind: AnnotationKind, style: AnnotationStyle,
        from start: CGPoint, to end: CGPoint, constrained: Bool, within bounds: CGRect
    ) -> Annotation? {
        let start = clamped(start, to: bounds)
        var end = clamped(end, to: bounds)
        if constrained {
            end = snapped(kind, from: start, to: end, within: bounds)
        }

        let dx = end.x - start.x
        let dy = end.y - start.y
        switch kind {
        case .arrow, .line:
            guard hypot(dx, dy) >= minimumDrag else { return nil }
            return Annotation(id: id, kind: kind, start: start, end: end, style: style)
        case .rectangle, .ellipse, .spotlight:
            guard abs(dx) >= minimumDrag || abs(dy) >= minimumDrag else { return nil }
            let x = AnnotationSpan.end(
                moving: end.x, anchor: start.x, within: bounds.minX...bounds.maxX, direction: dx)
            let y = AnnotationSpan.end(
                moving: end.y, anchor: start.y, within: bounds.minY...bounds.maxY, direction: dy)
            return Annotation(
                id: id, kind: kind,
                start: CGPoint(x: min(start.x, x), y: min(start.y, y)),
                end: CGPoint(x: max(start.x, x), y: max(start.y, y)), style: style)
        case .pen, .highlight, .mosaic, .text, .region, .step:
            return nil
        }
    }

    /// The step marker a press at `center` makes (M12.3): a plain circle, or one with an arrow to
    /// `tip` when the tip is far enough out (a press that did not move is a plain marker). ⇧ snaps
    /// the arrow to a multiple of 45°. Both points are kept inside the image. Unlike `make`, a
    /// press always makes one — a marker is a stamp, not a shape a click must not leave behind.
    static func step(
        id: Annotation.ID, number: Int, style: AnnotationStyle,
        at center: CGPoint, to tip: CGPoint, constrained: Bool, within bounds: CGRect
    ) -> Annotation {
        let center = clamped(center, to: bounds)
        var tip = clamped(tip, to: bounds)
        if constrained { tip = snapped(.step, from: center, to: tip, within: bounds) }
        let least = StepCounter.arrowMinDistance(size: style.stepSize)
        let hasArrow = hypot(tip.x - center.x, tip.y - center.y) >= least
        return Annotation(
            id: id, kind: .step, start: center, end: hasArrow ? tip : center, style: style,
            number: number)
    }

    /// The two points of a straight band (M12.7): what ⇧ makes of a highlighter's drag. The
    /// direction is the nearest of the eight an arrow snaps to, as far as the drag went, and
    /// both points are kept inside the picture.
    static func straightStroke(
        from start: CGPoint, to end: CGPoint, within bounds: CGRect
    ) -> [CGPoint] {
        let start = clamped(start, to: bounds)
        return [start, snapped(.highlight, from: start, to: end, within: bounds)]
    }

    /// The stroke a drag makes, from the points the mouse went through, or nil while the mouse
    /// has not gone as far as a drag has to from where it was pressed. A stroke that goes out and
    /// comes back is a stroke: how far it went counts, not where it ended.
    ///
    /// The points are as `StrokeSampling` kept them: inside the image. `kind` is a pen or a
    /// mosaic; for any other kind this is nil.
    static func stroke(
        id: Annotation.ID, kind: AnnotationKind, style: AnnotationStyle, through points: [CGPoint]
    ) -> Annotation? {
        guard kind.isStroke, let first = points.first, let last = points.last else { return nil }
        let reach = points.reduce(0) { max($0, hypot($1.x - first.x, $1.y - first.y)) }
        guard reach >= minimumDrag else { return nil }
        return Annotation(
            id: id, kind: kind, start: first, end: last, points: points, style: style)
    }

    static func clamped(_ point: CGPoint, to bounds: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX),
            y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    /// Where ⇧ puts `end`: on the nearest of the eight directions, as far as the drag went but
    /// not out of the image (an arrow, a line); or the corner of the largest square that the drag
    /// and the image leave room for.
    private static func snapped(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint, within bounds: CGRect
    ) -> CGPoint {
        let dx = end.x - start.x
        let dy = end.y - start.y
        switch kind {
        case .arrow, .line, .step, .highlight:
            let length = hypot(dx, dy)
            guard length > 0 else { return end }
            let step = Int((atan2(dy, dx) / (.pi / 4)).rounded())
            let direction = directions[(step + 8) % 8]
            var reach = length
            if direction.x > 0 {
                reach = min(reach, (bounds.maxX - start.x) / direction.x)
            } else if direction.x < 0 {
                reach = min(reach, (bounds.minX - start.x) / direction.x)
            }
            if direction.y > 0 {
                reach = min(reach, (bounds.maxY - start.y) / direction.y)
            } else if direction.y < 0 {
                reach = min(reach, (bounds.minY - start.y) / direction.y)
            }
            // The multiplication can land a hair outside, and the image is not to be left.
            return clamped(
                CGPoint(x: start.x + direction.x * reach, y: start.y + direction.y * reach),
                to: bounds)
        case .rectangle, .ellipse, .spotlight:
            let signX: CGFloat = dx < 0 ? -1 : 1
            let signY: CGFloat = dy < 0 ? -1 : 1
            let roomX = signX > 0 ? bounds.maxX - start.x : start.x - bounds.minX
            let roomY = signY > 0 ? bounds.maxY - start.y : start.y - bounds.minY
            let side = min(max(abs(dx), abs(dy)), roomX, roomY)
            return CGPoint(x: start.x + signX * side, y: start.y + signY * side)
        case .pen, .mosaic, .text, .region:
            // A stroke is not made from two points, and ⇧ does nothing to it.
            return end
        }
    }
}
