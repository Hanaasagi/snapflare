import CoreGraphics
import Testing

@testable import SnapFlare

/// The two scales of the block slider (M12.3): a percent spans 0…100 whatever its range (the dim
/// and the strength, exactly as `BlockSliderGeometry` always computed), and points span their
/// range itself (the diameter of a step marker). Plain numbers, no view.
@Suite("BlockSliderScale")
struct BlockSliderScaleTests {
    @Test("the percent scale is the geometry it always was")
    func percentParity() {
        let scale = BlockSliderScale.percent(range: 25...100)
        #expect(scale.value(at: 56, width: 112) == 50)
        #expect(scale.value(at: 0, width: 112) == 25)
        #expect(scale.value(at: 500, width: 112) == 100)
        #expect(scale.fillWidth(for: 50, width: 112) == 56)
        #expect(abs(scale.fillWidth(for: 55, width: 132) - 72.6) < 0.0001)
        #expect(scale.label(for: 55) == "55%")
        #expect(scale.stepped(55, by: 5) == 60)
        #expect(scale.accessibilityStep == 5)
        // The dim's range begins above 0: the left end of the block is the least, not 0.
        let dim = BlockSliderScale.percent(range: 10...90)
        #expect(dim.value(at: 0, width: 132) == 10)
        #expect(dim.value(at: 132, width: 132) == 90)
    }

    @Test("the points scale spans its range: left edge least, right edge most")
    func pointsMapping() {
        let scale = BlockSliderScale.points(range: 16...96)
        #expect(scale.value(at: 0, width: 112) == 16)
        #expect(scale.value(at: 112, width: 112) == 96)
        #expect(scale.value(at: 56, width: 112) == 56)
        #expect(scale.value(at: -50, width: 112) == 16)
        #expect(scale.value(at: 500, width: 112) == 96)
        #expect(scale.label(for: 28) == "28pt")
    }

    @Test("the points fill is how far along the range the value is")
    func pointsFill() {
        let scale = BlockSliderScale.points(range: 16...96)
        #expect(scale.fillWidth(for: 16, width: 100) == 0)
        #expect(scale.fillWidth(for: 96, width: 100) == 100)
        #expect(scale.fillWidth(for: 56, width: 100) == 50)
        // Outside the domain does not draw outside the block.
        #expect(scale.fillWidth(for: 200, width: 100) == 100)
        #expect(scale.fillWidth(for: 0, width: 100) == 0)
    }

    @Test("a degenerate block stands for the least, and a step stops at the ends")
    func degenerateAndSteps() {
        let scale = BlockSliderScale.points(range: 16...96, step: 2)
        #expect(scale.value(at: 30, width: 0) == 16)
        #expect(scale.value(at: .nan, width: 112) == 16)
        #expect(scale.stepped(28, by: 2) == 30)
        #expect(scale.stepped(95, by: 2) == 96)
        #expect(scale.stepped(17, by: -2) == 16)
        #expect(scale.accessibilityStep == 2)
    }
}
