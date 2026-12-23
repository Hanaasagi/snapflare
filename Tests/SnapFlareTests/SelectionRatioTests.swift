import Testing

@testable import SnapFlare

@Suite("SelectionRatio")
struct SelectionRatioTests {
    // MARK: - Components

    @Test(".free has nil components")
    func freeComponents() {
        #expect(SelectionRatio.free.components == nil)
    }

    @Test(".square has 1:1 components")
    func squareComponents() {
        let c = SelectionRatio.square.components
        #expect(c?.width == 1)
        #expect(c?.height == 1)
    }

    @Test(".r4x3 has 4:3 components")
    func r4x3Components() {
        let c = SelectionRatio.r4x3.components
        #expect(c?.width == 4)
        #expect(c?.height == 3)
    }

    @Test(".r16x9 has 16:9 components")
    func r16x9Components() {
        let c = SelectionRatio.r16x9.components
        #expect(c?.width == 16)
        #expect(c?.height == 9)
    }

    @Test(".r9x16 has 9:16 components")
    func r9x16Components() {
        let c = SelectionRatio.r9x16.components
        #expect(c?.width == 9)
        #expect(c?.height == 16)
    }

    // MARK: - Labels

    @Test(".free label is non-empty")
    func freeLabelNonEmpty() {
        // The label is localized; just verify it is non-empty.
        #expect(!SelectionRatio.free.label.isEmpty)
    }

    @Test(".square label is 1:1")
    func squareLabel() {
        #expect(SelectionRatio.square.label == "1:1")
    }

    @Test(".r4x3 label is 4:3")
    func r4x3Label() {
        #expect(SelectionRatio.r4x3.label == "4:3")
    }

    @Test(".r16x9 label is 16:9")
    func r16x9Label() {
        #expect(SelectionRatio.r16x9.label == "16:9")
    }

    @Test(".r9x16 label is 9:16")
    func r9x16Label() {
        #expect(SelectionRatio.r9x16.label == "9:16")
    }

    // MARK: - Cycling

    @Test("next cycles through all ratios and wraps back to free")
    func nextCyclesAll() {
        let ordered: [SelectionRatio] = [.free, .square, .r4x3, .r16x9, .r9x16]
        for (i, ratio) in ordered.enumerated() {
            let expected = ordered[(i + 1) % ordered.count]
            #expect(ratio.next == expected, "\(ratio).next should be \(expected)")
        }
    }
}
