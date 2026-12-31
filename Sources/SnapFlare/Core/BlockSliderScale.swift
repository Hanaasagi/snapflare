import CoreGraphics

/// What a block slider's block stands for (F-005, M10.8, M12.3): the span of values its left and
/// right edges map to, the range a value is kept in, the unit its number is written with, and how
/// far one step of VoiceOver moves it.
///
/// Two scales share one control. A **percent** scale (the dim of a spotlight, the strength of a
/// mosaic, the opacity of a watermark) spans 0…100 whatever its range: the block is the whole
/// scale, the filled part is as wide as the number says, and a range that begins above 0 is a
/// block that cannot be dragged to its left end. A **points** scale (the diameter of a step
/// marker) spans its range itself: the left edge is the least, the right edge the most, and the
/// filled part is how far along the range the value is.
///
/// All of it is plain arithmetic, tested without a view. `BlockSliderGeometry` is the percent
/// scale kept as the convenience it was, so the dim and the strength read exactly as before.
struct BlockSliderScale: Hashable, Sendable {
    /// The values the left and right edges of the block stand for.
    let domain: ClosedRange<Int>
    /// The values a value is kept in: a subset of `domain` for a percent, the domain itself for
    /// points.
    let range: ClosedRange<Int>
    /// What follows the number: "%" or "pt".
    let unit: String
    /// How far one step of VoiceOver's increment and decrement moves the value.
    let accessibilityStep: Int

    /// The percent scale: the block is 0…100, the value is kept in `range`, the number is a percent.
    static func percent(range: ClosedRange<Int>) -> BlockSliderScale {
        BlockSliderScale(domain: 0...100, range: range, unit: "%", accessibilityStep: 5)
    }

    /// The points scale: the block is `range` itself, the number is a size in points.
    static func points(range: ClosedRange<Int>, step: Int = 2) -> BlockSliderScale {
        BlockSliderScale(domain: range, range: range, unit: "pt", accessibilityStep: step)
    }

    /// The value the point `x` of a block `width` points wide stands for: its share of the domain,
    /// rounded to a whole one and kept in `range`. A point beyond either end stands for the nearest
    /// end of the range; a block with no width, or a point that is not a number, stands for the
    /// least.
    func value(at x: CGFloat, width: CGFloat) -> Int {
        guard width > 0, x.isFinite else { return range.lowerBound }
        let share = x / width
        let raw = Double(domain.lowerBound) + share * Double(domain.upperBound - domain.lowerBound)
        return clamped(Int(raw.rounded()))
    }

    /// How wide the filled part of a block `width` points wide is for `value`: its share of the
    /// domain, so a percent fills as wide as its number and a point fills as far along its range.
    /// A value outside the domain does not draw outside the block.
    func fillWidth(for value: Int, width: CGFloat) -> CGFloat {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else { return 0 }
        let share = CGFloat(value - domain.lowerBound) / CGFloat(span)
        return width * min(max(share, 0), 1)
    }

    /// The number as it is written in the block, with its unit.
    func label(for value: Int) -> String { "\(value)\(unit)" }

    /// `value` moved by `delta` and kept in `range`: a step of VoiceOver.
    func stepped(_ value: Int, by delta: Int) -> Int { clamped(value + delta) }

    /// `value`, or the nearest end of `range` when it is outside it.
    func clamped(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
