import CoreGraphics

/// Changing the size of a box with a handle, with the two keys that change what the handle does
/// (M10.7): ⇧ keeps the proportions the box had when the drag began, and ⌥ keeps its middle where
/// it is, so that the box grows or shrinks to both sides.
///
/// Every step of a drag is worked out from the box the drag began with, and not from the step
/// before, so that pressing or letting go of a key in the middle of a drag leaves nothing behind.
/// With no key held it is `AnnotationSpan.resized`: a corner moves two edges, a middle moves one,
/// and taken past the opposite edge the box turns over.
///
/// The rectangles are in any one set of units, with the y axis pointing down; the box is kept
/// inside `bounds`, and no side of it is shorter than `minimum`.
enum BoxResizing {
    /// The box with the part of it that `handle` stands for taken to `point`.
    ///
    /// - Parameters:
    ///   - proportional: ⇧ is held. The box keeps its width to height ratio: a corner takes the
    ///     size the mouse has along the diagonal, and an edge takes the size it asks for in its
    ///     own direction, with the other direction following round the middle.
    ///   - fromCenter: ⌥ is held. The middle stays, and the side opposite the handle is as far
    ///     from it as the handle is, on the other side.
    ///   - minimum: The shortest a side can be; with ⇧ it is the shorter side that counts.
    /// - Returns: The box as it was, for a handle that a box does not have.
    static func resized(
        _ box: CGRect, by handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect,
        proportional: Bool, fromCenter: Bool, minimum: CGFloat = AnnotationSpan.minimum
    ) -> CGRect {
        guard let direction = Self.direction(of: handle) else { return box }
        guard proportional || fromCenter else {
            let corners = AnnotationSpan.resized(
                box, by: handle, to: point, within: bounds, minimum: minimum)
            return CGRect(
                x: corners.topLeft.x, y: corners.topLeft.y,
                width: corners.bottomRight.x - corners.topLeft.x,
                height: corners.bottomRight.y - corners.topLeft.y)
        }

        let isCorner = direction.x != 0 && direction.y != 0
        if proportional {
            return isCorner
                ? proportionalCorner(
                    box, direction, to: point, within: bounds, fromCenter: fromCenter,
                    minimum: minimum)
                : proportionalEdge(
                    box, direction, to: point, within: bounds, fromCenter: fromCenter,
                    minimum: minimum)
        }
        return centered(box, direction, to: point, within: bounds, minimum: minimum)
    }

    /// Which way the handle is from the middle of the box, on each axis: -1, 0 or 1. Nil for a
    /// handle that is not one of the eight of a box.
    private static func direction(of handle: AnnotationHandle) -> (x: CGFloat, y: CGFloat)? {
        switch handle {
        case .topLeft: (-1, -1)
        case .topRight: (1, -1)
        case .bottomRight: (1, 1)
        case .bottomLeft: (-1, 1)
        case .top: (0, -1)
        case .right: (1, 0)
        case .bottom: (0, 1)
        case .left: (-1, 0)
        case .start, .end, .bend, .textSize, .calloutTip: nil
        }
    }

    // MARK: ⌥ alone

    /// Each direction the handle moves in is worked out on its own: the box is as far from its
    /// middle on each side as the mouse is, kept inside `bounds` and not shorter than `minimum`.
    private static func centered(
        _ box: CGRect, _ direction: (x: CGFloat, y: CGFloat), to point: CGPoint,
        within bounds: CGRect, minimum: CGFloat
    ) -> CGRect {
        let center = CGPoint(x: box.midX, y: box.midY)
        var halfWidth = box.width / 2
        var halfHeight = box.height / 2
        if direction.x != 0 {
            halfWidth = half(
                abs(point.x - center.x), around: center.x, within: bounds.minX...bounds.maxX,
                minimum: minimum)
        }
        if direction.y != 0 {
            halfHeight = half(
                abs(point.y - center.y), around: center.y, within: bounds.minY...bounds.maxY,
                minimum: minimum)
        }
        return CGRect(
            x: center.x - halfWidth, y: center.y - halfHeight, width: 2 * halfWidth,
            height: 2 * halfHeight)
    }

    /// Half of a side that is `wanted` from the middle, which has `range` to go in: not less
    /// than half the shortest side and not more than the middle has room for on either side.
    /// Where the two disagree, which is when the bounds are not as long as the shortest side, the
    /// room is what counts.
    private static func half(
        _ wanted: CGFloat, around middle: CGFloat, within range: ClosedRange<CGFloat>,
        minimum: CGFloat
    ) -> CGFloat {
        let room = max(0, min(middle - range.lowerBound, range.upperBound - middle))
        return min(max(wanted, minimum / 2), room)
    }

    // MARK: ⇧

    /// A corner: the box is the size the mouse has along the diagonal from the point that stays
    /// to the corner. `along` is how many times the box that is: 1 for the box as it was, and
    /// less than 0 when the mouse is past the point that stays, so the box turned over.
    private static func proportionalCorner(
        _ box: CGRect, _ direction: (x: CGFloat, y: CGFloat), to point: CGPoint,
        within bounds: CGRect, fromCenter: Bool, minimum: CGFloat
    ) -> CGRect {
        let center = CGPoint(x: box.midX, y: box.midY)
        // The point that stays: the middle with ⌥, or else the corner opposite the handle.
        let anchor =
            fromCenter
            ? center
            : CGPoint(
                x: center.x - direction.x * box.width / 2,
                y: center.y - direction.y * box.height / 2)
        // From it to the handle, as the box was when the drag began.
        let scale: CGFloat = fromCenter ? 0.5 : 1
        let vector = CGPoint(
            x: direction.x * box.width * scale, y: direction.y * box.height * scale)
        let along =
            ((point.x - anchor.x) * vector.x + (point.y - anchor.y) * vector.y)
            / (vector.x * vector.x + vector.y * vector.y)

        let least = max(minimum / box.width, minimum / box.height)
        // How many times the vector the corner can go one way before a corner of the box leaves
        // the image.
        func most(_ way: CGFloat) -> CGFloat {
            let roomX: CGFloat
            let roomY: CGFloat
            if fromCenter {
                roomX = min(anchor.x - bounds.minX, bounds.maxX - anchor.x)
                roomY = min(anchor.y - bounds.minY, bounds.maxY - anchor.y)
            } else {
                roomX = way * vector.x > 0 ? bounds.maxX - anchor.x : anchor.x - bounds.minX
                roomY = way * vector.y > 0 ? bounds.maxY - anchor.y : anchor.y - bounds.minY
            }
            return max(0, min(roomX / abs(vector.x), roomY / abs(vector.y)))
        }

        let (way, times) = sized(
            wanted: abs(along), way: along < 0 ? -1 : 1, least: least, most: most)
        let corner = CGPoint(
            x: anchor.x + way * times * vector.x, y: anchor.y + way * times * vector.y)
        let opposite =
            fromCenter
            ? CGPoint(
                x: anchor.x - way * times * vector.x, y: anchor.y - way * times * vector.y)
            : anchor
        return CGRect(
            x: min(corner.x, opposite.x), y: min(corner.y, opposite.y),
            width: abs(corner.x - opposite.x), height: abs(corner.y - opposite.y))
    }

    /// An edge: the box has the size the mouse asks for in the direction of the edge, and the
    /// other direction follows in proportion, round the middle. With ⌥ the middle stays in the
    /// direction of the edge too; without it the opposite edge does.
    private static func proportionalEdge(
        _ box: CGRect, _ direction: (x: CGFloat, y: CGFloat), to point: CGPoint,
        within bounds: CGRect, fromCenter: Bool, minimum: CGFloat
    ) -> CGRect {
        let horizontal = direction.x != 0
        // The side that leads, the one the edge is the end of, and the one that follows.
        let lead = horizontal ? box.width : box.height
        let other = horizontal ? box.height : box.width
        let side = horizontal ? direction.x : direction.y
        let middle = horizontal ? box.midX : box.midY
        let otherMiddle = horizontal ? box.midY : box.midX
        let leadRange = horizontal ? bounds.minX...bounds.maxX : bounds.minY...bounds.maxY
        let otherRange = horizontal ? bounds.minY...bounds.maxY : bounds.minX...bounds.maxX

        let anchor = fromCenter ? middle : middle - side * lead / 2
        let mouse = horizontal ? point.x : point.y
        // How far the mouse is from the point that stays, towards the side the edge was on:
        // negative when it is past it, and the box turned over.
        let offset = (mouse - anchor) * side
        let wanted = (fromCenter ? 2 : 1) * abs(offset) / lead

        let least = max(minimum / lead, minimum / other)
        let otherRoom =
            2
            * max(0, min(otherMiddle - otherRange.lowerBound, otherRange.upperBound - otherMiddle))
        func most(_ way: CGFloat) -> CGFloat {
            let leadRoom: CGFloat
            if fromCenter {
                leadRoom =
                    2 * max(0, min(middle - leadRange.lowerBound, leadRange.upperBound - middle))
            } else {
                leadRoom =
                    way * side > 0 ? leadRange.upperBound - anchor : anchor - leadRange.lowerBound
            }
            return max(0, min(leadRoom / lead, otherRoom / other))
        }

        let (way, times) = sized(wanted: wanted, way: offset < 0 ? -1 : 1, least: least, most: most)
        let newLead = times * lead
        let newOther = times * other
        let leadStart: CGFloat
        if fromCenter {
            leadStart = middle - newLead / 2
        } else {
            let end = anchor + way * side * newLead
            leadStart = min(anchor, end)
        }
        let otherStart = otherMiddle - newOther / 2
        return horizontal
            ? CGRect(x: leadStart, y: otherStart, width: newLead, height: newOther)
            : CGRect(x: otherStart, y: leadStart, width: newOther, height: newLead)
    }

    /// The size, in times what it was, and the way, of a box that wants to be `wanted` times as
    /// large on the side that `way` says: not smaller than `least`, and not larger than `most`
    /// of that way. When the image has no room for the smallest on that side the box goes to the
    /// other side, if it has room there, and else as far as it goes.
    private static func sized(
        wanted: CGFloat, way: CGFloat, least: CGFloat, most: (CGFloat) -> CGFloat
    ) -> (way: CGFloat, times: CGFloat) {
        if most(way) >= least {
            return (way, min(max(wanted, least), most(way)))
        }
        if most(-way) >= least { return (-way, least) }
        return (way, most(way))
    }
}
