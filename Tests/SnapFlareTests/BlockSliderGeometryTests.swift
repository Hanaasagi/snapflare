import CoreGraphics
import Testing

@testable import SnapFlare

/// The arithmetic of the block slider (F-005, M10.8, ADR-046): the position of the mouse in the
/// block is a percentage, the filled part is as wide as the number says, and a step of VoiceOver
/// moves the number by five. Plain numbers, with no view.
@Suite("BlockSliderGeometry")
struct BlockSliderGeometryTests {
    /// The range of the mosaic's strength, which does not begin at 0.
    private let strength = 25...100

    @Test("A point of the block stands for its share of the width in percent")
    func pointToValue() {
        // 112 points across, as the block of the mosaic is: 1 point is 0.89 %.
        #expect(BlockSliderGeometry.value(at: 56, width: 112, in: 0...100) == 50)
        #expect(BlockSliderGeometry.value(at: 112, width: 112, in: 0...100) == 100)
        #expect(BlockSliderGeometry.value(at: 0, width: 112, in: 0...100) == 0)
        #expect(BlockSliderGeometry.value(at: 28, width: 112, in: 0...100) == 25)
        #expect(BlockSliderGeometry.value(at: 132 * 0.55, width: 132, in: 0...100) == 55)
    }

    @Test("The value is a whole percent: the nearest one to the point")
    func rounding() {
        // 112 points: 56.0 is 50.0 %, 56.5 is 50.45 % and 57.0 is 50.89 %.
        #expect(BlockSliderGeometry.value(at: 56.5, width: 112, in: 0...100) == 50)
        #expect(BlockSliderGeometry.value(at: 57, width: 112, in: 0...100) == 51)
    }

    @Test("A point beyond the block, or below the least, stands for the nearest end of the range")
    func clampsToTheRange() {
        #expect(BlockSliderGeometry.value(at: -40, width: 112, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: 0, width: 112, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: 10, width: 112, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: 500, width: 112, in: strength) == 100)
        // The dim of a spotlight goes from 10 to 90, and the block is 132 points across.
        #expect(BlockSliderGeometry.value(at: 0, width: 132, in: 10...90) == 10)
        #expect(BlockSliderGeometry.value(at: 132, width: 132, in: 10...90) == 90)
    }

    @Test("A block with no width, or a point that is not a number, stands for the least")
    func degenerate() {
        #expect(BlockSliderGeometry.value(at: 30, width: 0, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: 30, width: -5, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: .nan, width: 112, in: strength) == 25)
        #expect(BlockSliderGeometry.value(at: .infinity, width: 112, in: strength) == 25)
    }

    @Test("The filled part is as wide as the number says, from the left edge, with no least")
    func fillWidth() {
        #expect(BlockSliderGeometry.fillWidth(for: 50, width: 112) == 56)
        #expect(BlockSliderGeometry.fillWidth(for: 100, width: 112) == 112)
        #expect(BlockSliderGeometry.fillWidth(for: 0, width: 112) == 0)
        #expect(abs(BlockSliderGeometry.fillWidth(for: 55, width: 132) - 72.6) < 0.0001)
        // A value outside the scale does not draw outside the block.
        #expect(BlockSliderGeometry.fillWidth(for: 140, width: 112) == 112)
        #expect(BlockSliderGeometry.fillWidth(for: -10, width: 112) == 0)
    }

    @Test("A step of VoiceOver moves the number by five and stops at the ends of the range")
    func steps() {
        #expect(BlockSliderGeometry.accessibilityStep == 5)
        #expect(BlockSliderGeometry.stepped(55, by: 5, in: 10...90) == 60)
        #expect(BlockSliderGeometry.stepped(55, by: -5, in: 10...90) == 50)
        #expect(BlockSliderGeometry.stepped(88, by: 5, in: 10...90) == 90)
        #expect(BlockSliderGeometry.stepped(12, by: -5, in: 10...90) == 10)
        #expect(BlockSliderGeometry.stepped(27, by: -5, in: strength) == 25)
        #expect(BlockSliderGeometry.stepped(98, by: 5, in: strength) == 100)
    }

    @Test("A value is kept within the range")
    func clamped() {
        #expect(BlockSliderGeometry.clamped(5, to: 10...90) == 10)
        #expect(BlockSliderGeometry.clamped(95, to: 10...90) == 90)
        #expect(BlockSliderGeometry.clamped(40, to: 10...90) == 40)
    }
}
