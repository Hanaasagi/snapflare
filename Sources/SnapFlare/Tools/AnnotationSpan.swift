import CoreGraphics

/// The rule for one side of a rectangle or an ellipse while it is drawn or resized: the side is
/// never shorter than a few points, and never leaves the image. The selection of a crop follows
/// the same rule with a longer side (`CropGeometry`).
enum AnnotationSpan {
    /// The side of a rectangle or an ellipse is not shorter than this, in image points. A
    /// rectangle that is a thread is neither something to hit nor something to see.
    static let minimum: CGFloat = 3

    /// Where the moving end of a side goes when the mouse is at `moving` and the other end stays
    /// at `anchor`. It is the mouse position kept inside `range`; when that is too close to the
    /// anchor, it is `minimum` away from it, on the side the mouse is on, or on the other side
    /// when the image ends there.
    ///
    /// - Parameters:
    ///   - direction: Which side to take when the mouse is exactly at the anchor: positive or
    ///     negative.
    ///   - minimum: How near to the anchor the end may be.
    static func end(
        moving: CGFloat, anchor: CGFloat, within range: ClosedRange<CGFloat>,
        direction: CGFloat, minimum: CGFloat = AnnotationSpan.minimum
    ) -> CGFloat {
        let inside = min(max(moving, range.lowerBound), range.upperBound)
        guard abs(inside - anchor) < minimum else { return inside }

        let sign: CGFloat = inside > anchor ? 1 : (inside < anchor ? -1 : (direction < 0 ? -1 : 1))
        let wanted = anchor + sign * minimum
        if range.contains(wanted) { return wanted }
        let other = anchor - sign * minimum
        if range.contains(other) { return other }
        // An image shorter than the side: as far as it goes.
        return min(max(wanted, range.lowerBound), range.upperBound)
    }

    /// The corners of `box` with the part of it that `handle` stands for taken to `point`, within
    /// `bounds`: a corner moves two edges and a middle moves one, the opposite edges stay. Taken
    /// past the opposite edge the box turns over, so the first corner is always the top left one.
    /// The handles of an arrow, which a box has none of, change nothing.
    static func resized(
        _ box: CGRect, by handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect,
        minimum: CGFloat = AnnotationSpan.minimum
    ) -> (topLeft: CGPoint, bottomRight: CGPoint) {
        var minX = box.minX
        var maxX = box.maxX
        var minY = box.minY
        var maxY = box.maxY

        switch handle {
        case .topLeft, .left, .bottomLeft:
            let x = end(
                moving: point.x, anchor: box.maxX, within: bounds.minX...bounds.maxX, direction: -1,
                minimum: minimum)
            (minX, maxX) = (min(x, box.maxX), max(x, box.maxX))
        case .topRight, .right, .bottomRight:
            let x = end(
                moving: point.x, anchor: box.minX, within: bounds.minX...bounds.maxX, direction: 1,
                minimum: minimum)
            (minX, maxX) = (min(x, box.minX), max(x, box.minX))
        default:
            break
        }
        switch handle {
        case .topLeft, .top, .topRight:
            let y = end(
                moving: point.y, anchor: box.maxY, within: bounds.minY...bounds.maxY, direction: -1,
                minimum: minimum)
            (minY, maxY) = (min(y, box.maxY), max(y, box.maxY))
        case .bottomLeft, .bottom, .bottomRight:
            let y = end(
                moving: point.y, anchor: box.minY, within: bounds.minY...bounds.maxY, direction: 1,
                minimum: minimum)
            (minY, maxY) = (min(y, box.minY), max(y, box.minY))
        default:
            break
        }
        return (CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY))
    }
}
