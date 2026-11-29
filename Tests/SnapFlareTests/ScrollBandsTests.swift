import Testing

@testable import SnapFlare

struct ScrollBandsTests {
    private let first = ScrollProbe(rowValues: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100])

    @Test("rows that stay at the top and at the bottom are found")
    func bothBands() {
        let second = ScrollProbe(rowValues: [10, 20, 99, 98, 97, 96, 95, 94, 90, 100])
        #expect(ScrollBands.between(first, second) == ScrollBands(top: 2, bottom: 2))
    }

    @Test("a bar at the top only")
    func headerOnly() {
        let second = ScrollProbe(rowValues: [10, 20, 99, 98, 97, 96, 95, 94, 93, 92])
        #expect(ScrollBands.between(first, second) == ScrollBands(top: 2, bottom: 0))
    }

    @Test("a bar at the bottom only")
    func footerOnly() {
        let second = ScrollProbe(rowValues: [99, 98, 97, 96, 95, 94, 93, 80, 90, 100])
        #expect(ScrollBands.between(first, second) == ScrollBands(top: 0, bottom: 3))
    }

    @Test("a page that moved everywhere has no bands")
    func noBands() {
        let second = ScrollProbe(rowValues: [99, 98, 97, 96, 95, 94, 93, 92, 91, 90])
        #expect(ScrollBands.between(first, second) == .none)
    }

    @Test("two frames that are the same have no bands, because there is nothing that moved")
    func sameFrames() {
        #expect(ScrollBands.between(first, first) == .none)
    }

    @Test("rows that are the same in the middle of the frame are not a band")
    func middleRowsAreNotABand() {
        let a = ScrollProbe(rowValues: [1, 2, 3, 4, 5, 6])
        let b = ScrollProbe(rowValues: [9, 2, 9, 9, 5, 9])
        #expect(ScrollBands.between(a, b) == .none)
    }

    @Test("a row that is only a little different still counts as the same")
    func smallDifferences() {
        // The rows differ by 1, by 1.5 (six over four pixels) and by 2 on average: 1.5 is the most
        // that is the same.
        let flat: [UInt8] = [100, 100, 100, 100]
        let a = ScrollProbe(rows: [flat, flat, flat, [50, 50, 50, 50]])
        let b = ScrollProbe(
            rows: [
                [101, 101, 101, 101], [102, 102, 101, 101], [102, 102, 102, 102], [80, 80, 80, 80],
            ]
        )
        #expect(ScrollBands.between(a, b) == ScrollBands(top: 2, bottom: 0))
    }

    @Test("blank rows next to a bar belong to it, they cannot tell the frames apart anyway")
    func blankRowsBelongToTheBar() {
        let a = ScrollProbe(rowValues: [10, 200, 200, 200, 50, 60, 70, 80, 90, 95])
        let b = ScrollProbe(rowValues: [10, 200, 200, 200, 70, 80, 90, 100, 110, 120])
        #expect(ScrollBands.between(a, b) == ScrollBands(top: 4, bottom: 0))
    }

    @Test("bars that would be more than half of the frame are not bars: the frame did not move")
    func barsAreNotMostOfTheFrame() {
        let a = ScrollProbe(rowValues: [1, 2, 3, 4, 5, 6, 7, 8])
        let b = ScrollProbe(rowValues: [1, 2, 3, 4, 5, 6, 99, 98])
        #expect(ScrollBands.between(a, b) == .none)
        let c = ScrollProbe(rowValues: [1, 2, 3, 4, 50, 60, 70, 80])
        #expect(ScrollBands.between(a, c) == ScrollBands(top: 4, bottom: 0))
    }

    @Test("frames of different sizes have no bands")
    func differentSizes() {
        let other = ScrollProbe(rowValues: [10, 20, 30])
        #expect(ScrollBands.between(first, other) == .none)
    }

    @Test("seen upside down, the bar at the top is the bar at the bottom")
    func mirrored() {
        #expect(ScrollBands(top: 3, bottom: 1).mirrored == ScrollBands(top: 1, bottom: 3))
        #expect(ScrollBands(top: 2, bottom: 0).mirrored == ScrollBands(top: 0, bottom: 2))
        #expect(ScrollBands.none.mirrored == .none)
    }
}
