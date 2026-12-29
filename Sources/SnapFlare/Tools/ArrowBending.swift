import CoreGraphics

/// Bending an arrow with its middle handle (M11.11, F-005). Like `LineResizing` and `BoxResizing`,
/// it is worked out from the arrow the drag began with, so the same call serves every step of the
/// drag and cancelling it is putting the original back.
///
/// An end that is dragged leaves the control point where it is, so the arc changes with it; that is
/// `Annotation.resized` and needs no rule of its own here.
///
/// The control point is off the curve: the arc reaches halfway towards it. It is not clamped, so
/// the curve may reach out of the picture; what is outside is cut when it is drawn.
enum ArrowBending {
    /// Where the control point goes when the middle handle is taken to `point`, or nil when the
    /// arrow is straight again.
    ///
    /// **Nothing is clamped** (M11.11, L4 2026-12-29): the handle goes where the mouse is, however
    /// far along the line between the ends or however far out of the picture. The arc can be pulled
    /// as deep as the user likes, and past the ends it makes a hook. What is painted outside the
    /// picture is cut, as anything else that hangs out of it is.
    ///
    /// - Parameters:
    ///   - symmetric: ⇧ is held: the handle stays on the perpendicular bisector of the line between
    ///     the ends, so the arc is the same on both sides. ⌥ does nothing to this handle.
    ///   - unit: The size of a point of the screen in image points, 1 / zoom, so that letting go
    ///     near the line feels the same at every zoom.
    /// - Returns: Nil when the handle is within `SelectionChrome.bendSnapToStraight` of the line
    ///   between the ends — the arrow is straight, and `bend` goes back to nil — and when the arrow
    ///   is too short to have a direction.
    static func control(
        from start: CGPoint, to end: CGPoint, handleAt point: CGPoint, symmetric: Bool,
        unit: CGFloat
    ) -> CGPoint? {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length >= AnnotationCreation.minimumDrag,
            let frame = ArrowCurve.relative(of: point, from: start, to: end)
        else { return nil }
        guard abs(frame.across) * length >= SelectionChrome.bendSnapToStraight * unit else {
            return nil
        }
        guard symmetric else { return point }
        return ArrowCurve.point(from: start, to: end, along: 0.5, across: frame.across)
    }
}
