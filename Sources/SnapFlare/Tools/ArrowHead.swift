import CoreGraphics

/// The triangle at the tip of an arrow (F-005). Its size follows the width of the line, so a
/// thicker arrow has a bigger head, and an arrow shorter than its head is all head.
struct ArrowHead: Sendable, Equatable {
    /// The point the arrow ends in.
    let tip: CGPoint
    /// The two corners at the back of the head.
    let first: CGPoint
    let second: CGPoint
    /// The middle of the back of the head: where the line of the arrow ends.
    let base: CGPoint

    /// The head of an arrow from `start` to `tip`, or nil when the two are the same point and
    /// the arrow has no direction.
    init?(from start: CGPoint, to tip: CGPoint, lineWidth: CGFloat) {
        let dx = tip.x - start.x
        let dy = tip.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return nil }
        let unitX = dx / length
        let unitY = dy / length

        let headLength = min(length, Self.baseLength + Self.lengthPerWidth * lineWidth)
        let halfWidth = headLength * Self.halfWidthRatio
        let base = CGPoint(x: tip.x - unitX * headLength, y: tip.y - unitY * headLength)

        self.tip = tip
        self.base = base
        // The two corners are on the normal of the direction, one to each side.
        self.first = CGPoint(x: base.x - unitY * halfWidth, y: base.y + unitX * halfWidth)
        self.second = CGPoint(x: base.x + unitY * halfWidth, y: base.y - unitX * halfWidth)
    }

    /// The head is 6 points long, plus 4 for each point of the width of the line: 14, 22 and 38
    /// for the three widths.
    static let baseLength: CGFloat = 6
    static let lengthPerWidth: CGFloat = 4
    /// Half of the back of the head, as a part of the length of the head.
    static let halfWidthRatio: CGFloat = 0.45
}
