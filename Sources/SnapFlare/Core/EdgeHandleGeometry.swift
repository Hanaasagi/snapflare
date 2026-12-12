import CoreGraphics

/// The shape of the handle that the panel of the decoration comes out by (F-005, M10.3): a lens
/// along the right edge of the canvas. Its straight side is on the edge, and its curved side goes
/// into the window from the top end of the edge to the bottom end of it, farthest in at the
/// middle, so that the curve meets the edge at both of its ends and leaves it gently.
///
/// The curve is a parabola, which is one quadratic curve to draw and one formula to hit-test: what
/// is drawn and what a press lands on are made by the same numbers, and cannot disagree.
///
/// This is arithmetic on a frame and has no view in it, so the rules are tested without one.
struct EdgeHandleGeometry: Equatable, Sendable {
    /// How far the curve goes into the window, at its farthest, which is the middle of the edge.
    static let depth: CGFloat = 26
    /// How wide the strip along the edge is where the pointer calls the handle up. The handle
    /// itself is deeper than that in the middle, and is the pointer's once it is up.
    static let triggerWidth: CGFloat = 12

    /// The frame the lens is in: as wide as it is deep, as high as the edge it is on. Its straight
    /// side is the right side of the frame.
    let frame: CGRect

    /// How far the curve is from the straight side at height `y`: nothing at the two ends, the
    /// whole of `frame.width` at the middle, and nothing outside the frame.
    func depth(atY y: CGFloat) -> CGFloat {
        guard frame.height > 0, y >= frame.minY, y <= frame.maxY else { return 0 }
        let along = (y - frame.minY) / frame.height
        return 4 * frame.width * along * (1 - along)
    }

    /// Whether `point` is on the lens, its edge too: between the straight side and the curve.
    func contains(_ point: CGPoint) -> Bool {
        guard frame.width > 0, point.y >= frame.minY, point.y <= frame.maxY,
            point.x <= frame.maxX
        else { return false }
        return point.x >= frame.maxX - depth(atY: point.y)
    }

    /// The curved side alone, from the top end of the edge to the bottom end, to be stroked.
    func curve() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: frame.maxX, y: frame.minY))
        path.addQuadCurve(
            to: CGPoint(x: frame.maxX, y: frame.maxY),
            control: CGPoint(x: frame.maxX - 2 * frame.width, y: frame.midY))
        return path
    }

    /// The lens: the curved side, closed by the straight one on the edge, to be filled.
    func lens() -> CGPath {
        let path = CGMutablePath()
        path.addPath(curve())
        path.closeSubpath()
        return path
    }
}
