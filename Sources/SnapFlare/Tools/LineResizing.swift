import CoreGraphics

/// Taking one end of an arrow or a line to the mouse while ⇧ puts the line on a multiple of 45°
/// and ⌥ moves the other end the opposite way, round the middle (M10.7). Like `BoxResizing`, it
/// is worked out from the line the drag began with.
enum LineResizing {
    /// The two ends of the line with the one that `handle` stands for taken to `point`.
    ///
    /// - Parameters:
    ///   - snapped: ⇧ is held. The line goes along the nearest of the eight directions from the
    ///     point that stays, as long as the mouse is from it.
    ///   - fromCenter: ⌥ is held. The point that stays is the middle of the line, and the other
    ///     end is as far from it on the other side as the end that moves.
    ///   - bounds: Both ends are kept inside it, by making the line shorter and not by bending
    ///     it.
    /// - Returns: Nil for a handle that is not an end, and when the shortest line has no room.
    static func resized(
        start: CGPoint, end: CGPoint, handle: AnnotationHandle, to point: CGPoint,
        within bounds: CGRect, snapped: Bool, fromCenter: Bool
    ) -> (start: CGPoint, end: CGPoint)? {
        guard handle == .start || handle == .end else { return nil }
        let loose = handle == .start ? start : end
        let fixed = handle == .start ? end : start
        let anchor =
            fromCenter ? CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2) : fixed
        let reaches: CGFloat = fromCenter ? 2 : 1

        let target = AnnotationCreation.clamped(point, to: bounds)
        var dx = target.x - anchor.x
        var dy = target.y - anchor.y
        if snapped {
            let length = hypot(dx, dy)
            if length > 0 {
                let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
                dx = length * cos(angle)
                dy = length * sin(angle)
            }
        }
        // As far as the image has room for, in the same direction; with ⌥ both ends count.
        var share: CGFloat = 1
        share = min(
            share, room(dx, from: anchor.x, within: bounds.minX...bounds.maxX, both: fromCenter))
        share = min(
            share, room(dy, from: anchor.y, within: bounds.minY...bounds.maxY, both: fromCenter))
        dx *= share
        dy *= share

        // Not shorter than a drag has to be: the shortest line, towards the mouse, or the way
        // the line went when the mouse is right on the point that stays.
        let length = hypot(dx, dy) * reaches
        if length < AnnotationCreation.minimumDrag {
            var ux = dx
            var uy = dy
            var norm = hypot(ux, uy)
            if norm == 0 {
                ux = loose.x - fixed.x
                uy = loose.y - fixed.y
                norm = hypot(ux, uy)
            }
            if norm == 0 {
                ux = 1
                uy = 0
                norm = 1
            }
            dx = ux / norm * AnnotationCreation.minimumDrag / reaches
            dy = uy / norm * AnnotationCreation.minimumDrag / reaches
        }

        let moved = CGPoint(x: anchor.x + dx, y: anchor.y + dy)
        let other = fromCenter ? CGPoint(x: anchor.x - dx, y: anchor.y - dy) : fixed
        // At the edge of the image there may be no room for the shortest line.
        guard Self.within(moved, bounds), Self.within(other, bounds) else { return nil }
        return handle == .start ? (moved, other) : (other, moved)
    }

    /// The share, from 0 to 1, of the step `delta` that can be taken from `origin` inside
    /// `range`; with `both`, the step the other way has to fit as well.
    private static func room(
        _ delta: CGFloat, from origin: CGFloat, within range: ClosedRange<CGFloat>, both: Bool
    ) -> CGFloat {
        guard delta != 0 else { return 1 }
        let forward = delta > 0 ? range.upperBound - origin : origin - range.lowerBound
        let backward = delta > 0 ? origin - range.lowerBound : range.upperBound - origin
        var share = forward / abs(delta)
        if both { share = min(share, backward / abs(delta)) }
        return max(0, min(1, share))
    }

    /// Inside, the edge of `bounds` included, give or take the error of a multiplication.
    private static func within(_ point: CGPoint, _ bounds: CGRect) -> Bool {
        let slack: CGFloat = 1e-9
        return point.x >= bounds.minX - slack && point.x <= bounds.maxX + slack
            && point.y >= bounds.minY - slack && point.y <= bounds.maxY + slack
    }
}
