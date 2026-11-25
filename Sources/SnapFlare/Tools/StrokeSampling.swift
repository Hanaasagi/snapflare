import CoreGraphics

/// Which of the points the mouse goes by a stroke keeps (F-005). The mouse reports a point many
/// times a second, and slowly dragged it reports the same place again and again, so the points
/// that are no news are left out: a stroke of a long drag stays a few thousand points.
enum StrokeSampling {
    /// A point nearer than this, in image points, to the last one kept is left out.
    static let minimumStep: CGFloat = 1

    /// Adds the point the mouse is at to `points`, the points of a stroke, kept inside `bounds`
    /// (the image). The first point is always kept. Any other is kept when it is at least
    /// `minimumStep` from the last one kept, which is the one it is measured from, so a slow drag
    /// is not lost one small step at a time.
    ///
    /// - Parameter isLast: The mouse was let go here. The stroke ends where the mouse did, so the
    ///   point is kept however near it is, unless it is the very place of the last point.
    static func add(
        _ point: CGPoint, to points: inout [CGPoint], within bounds: CGRect, isLast: Bool = false
    ) {
        let point = AnnotationCreation.clamped(point, to: bounds)
        guard let last = points.last else {
            points.append(point)
            return
        }
        guard point != last else { return }
        guard isLast || hypot(point.x - last.x, point.y - last.y) >= minimumStep else { return }
        points.append(point)
    }
}
