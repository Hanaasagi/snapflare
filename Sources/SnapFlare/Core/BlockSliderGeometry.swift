import CoreGraphics

/// The arithmetic of the block slider as a percent (F-005, M10.8, ADR-046): the dim of a spotlight
/// and the strength of a mosaic. It is the percent scale of `BlockSliderScale` kept as the
/// convenience it was, so those two read exactly as before; the general control (and the points
/// scale of a step marker, M12.3) goes through `BlockSliderScale` directly.
///
/// The block is the whole scale: its left edge is 0 % and its right edge 100 %, whatever the range
/// of the value is, so the filled part is as wide as the number in the block says. A value that
/// has a least above 0 (a dim of 10 %, a mosaic of 25 %) is a block that cannot be dragged to its
/// left end. All of it is plain arithmetic, tested without a view.
enum BlockSliderGeometry {
    /// What one step of VoiceOver's increment and decrement is, in percent.
    static let accessibilityStep = BlockSliderScale.percent(range: 0...100).accessibilityStep

    /// `value`, or the nearest end of `range` when it is outside it.
    static func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
        BlockSliderScale.percent(range: range).clamped(value)
    }

    /// The value that the point `x` of a block `width` points wide stands for: its share of the
    /// width in percent, rounded to a whole one, and within `range`.
    static func value(at x: CGFloat, width: CGFloat, in range: ClosedRange<Int>) -> Int {
        BlockSliderScale.percent(range: range).value(at: x, width: width)
    }

    /// How wide the filled part of a block `width` points wide is for `value` (a percent).
    static func fillWidth(for value: Int, width: CGFloat) -> CGFloat {
        BlockSliderScale.percent(range: 0...100).fillWidth(for: value, width: width)
    }

    /// `value` moved by `delta` percent and kept within `range`: a step of VoiceOver.
    static func stepped(_ value: Int, by delta: Int, in range: ClosedRange<Int>) -> Int {
        BlockSliderScale.percent(range: range).stepped(value, by: delta)
    }
}
