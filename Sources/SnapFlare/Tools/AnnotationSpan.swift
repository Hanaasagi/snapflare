import CoreGraphics

/// The rule for one side of a rectangle or an ellipse while it is drawn or resized: the side is
/// never shorter than a few points, and never leaves the image.
enum AnnotationSpan {
    /// The side of a rectangle or an ellipse is not shorter than this, in image points. A
    /// rectangle that is a thread is neither something to hit nor something to see.
    static let minimum: CGFloat = 3

    /// Where the moving end of a side goes when the mouse is at `moving` and the other end stays
    /// at `anchor`. It is the mouse position kept inside `range`; when that is too close to the
    /// anchor, it is `minimum` away from it, on the side the mouse is on, or on the other side
    /// when the image ends there.
    ///
    /// - Parameter direction: Which side to take when the mouse is exactly at the anchor: positive
    ///   or negative.
    static func end(
        moving: CGFloat, anchor: CGFloat, within range: ClosedRange<CGFloat>,
        direction: CGFloat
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
}
