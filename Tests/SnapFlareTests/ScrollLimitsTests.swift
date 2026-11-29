import Testing

@testable import SnapFlare

struct ScrollLimitsTests {
    @Test("a narrow selection is limited by its height")
    func narrowSelections() {
        for width in [1, 640, 1_600, 2_000, 2_666] {
            #expect(ScrollLimits.maximumHeight(forWidth: width) == 30_000, "width \(width)")
        }
    }

    @Test("a wide selection is limited by its area")
    func wideSelections() {
        #expect(ScrollLimits.maximumHeight(forWidth: 2_667) == 29_996)
        #expect(ScrollLimits.maximumHeight(forWidth: 3_024) == 26_455)
        #expect(ScrollLimits.maximumHeight(forWidth: 5_120) == 15_625)
        #expect(ScrollLimits.maximumHeight(forWidth: 6_016) == 13_297)
    }

    @Test("the area never goes past the limit, and the limit it gets is the largest one that fits")
    func areaIsTheLimit() {
        for width in stride(from: 1, through: 8_000, by: 37) {
            let height = ScrollLimits.maximumHeight(forWidth: width)
            #expect(height <= ScrollLimits.maximumRows, "width \(width)")
            #expect(width * height <= ScrollLimits.maximumPixels, "width \(width)")
            #expect(
                height == ScrollLimits.maximumRows
                    || width * (height + 1) > ScrollLimits.maximumPixels,
                "width \(width)")
        }
    }

    @Test("a width of nothing does not divide by zero")
    func noWidth() {
        #expect(ScrollLimits.maximumHeight(forWidth: 0) == 30_000)
        #expect(ScrollLimits.maximumHeight(forWidth: -5) == 30_000)
    }

    @Test("the limit is near from nine tenths of the rows, and not at the limit itself")
    func nearTheLimit() {
        #expect(!ScrollLimits.isNear(height: 0, of: 30_000))
        #expect(!ScrollLimits.isNear(height: 26_999, of: 30_000))
        #expect(ScrollLimits.isNear(height: 27_000, of: 30_000))
        #expect(ScrollLimits.isNear(height: 29_999, of: 30_000))
        #expect(!ScrollLimits.isNear(height: 30_000, of: 30_000))
        #expect(!ScrollLimits.isNear(height: 31_000, of: 30_000))
        // A limit that is not a round number: nine tenths of 29,996 is 26,996.4.
        #expect(!ScrollLimits.isNear(height: 26_996, of: 29_996))
        #expect(ScrollLimits.isNear(height: 26_997, of: 29_996))
    }
}
