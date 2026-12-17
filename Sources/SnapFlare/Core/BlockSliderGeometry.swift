import CoreGraphics

/// The arithmetic of the block slider of the attribute card (F-005, M10.8, ADR-046): which value
/// a point of the block stands for, how wide the filled part is, and what one step of VoiceOver
/// does.
///
/// The block is the whole scale: its left edge is 0 % and its right edge 100 %, whatever the
/// range of the value is, so the filled part is as wide as the number in the block says. A value
/// that has a least above 0 (a dim of 10 %, a mosaic of 25 %) is a block that cannot be dragged
/// to its left end. All of it is plain arithmetic, tested without a view.
enum BlockSliderGeometry {
    /// What one step of VoiceOver's increment and decrement is, in percent.
    static let accessibilityStep = 5

    /// `value`, or the nearest end of `range` when it is outside it.
    static func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// The value that the point `x` of a block `width` points wide stands for: its share of the
    /// width in percent, rounded to a whole one, and within `range`. A point beyond either end of
    /// the block stands for the nearest end of the range, which is what a drag that has left the
    /// block does; a block with no width, or a point that is not a number, stands for the least.
    static func value(at x: CGFloat, width: CGFloat, in range: ClosedRange<Int>) -> Int {
        guard width > 0, x.isFinite else { return range.lowerBound }
        let percent = (x / width * 100).rounded()
        return Int(min(max(percent, Double(range.lowerBound)), Double(range.upperBound)))
    }

    /// How wide the filled part of a block `width` points wide is for `value`.
    static func fillWidth(for value: Int, width: CGFloat) -> CGFloat {
        width * CGFloat(min(max(value, 0), 100)) / 100
    }

    /// `value` moved by `delta` percent and kept within `range`: a step of VoiceOver.
    static func stepped(_ value: Int, by delta: Int, in range: ClosedRange<Int>) -> Int {
        clamped(value + delta, to: range)
    }
}
