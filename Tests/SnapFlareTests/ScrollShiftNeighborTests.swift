import CoreGraphics
import Testing

@testable import SnapFlare

/// Distances that are off by a row or two. In lines of text the rows are alike, and the rows that
/// tell a distance from the one next to it are few: the estimator must find them, or refuse.
struct ScrollShiftNeighborTests {
    private let estimator = ScrollShiftEstimator()

    /// What the estimator says about the frames of a window of `height` rows at `first` and at
    /// `second`.
    private func estimate(
        _ page: ScrollDocument, height: Int, from first: Int, to second: Int
    ) throws -> ScrollShift {
        let scene = ScrollScene(page: page, height: height)
        let one = try #require(ScrollProbe(scene.frame(at: first)))
        let two = try #require(ScrollProbe(scene.frame(at: second)))
        return estimator.estimate(from: one, to: two, bands: ScrollBands.between(one, two))
    }

    @Test("the rows that tell a distance from its neighbor are found, in lines of text")
    func neighborsInLines() throws {
        // The rows that the search starts with do not include the ones where 14 and 15 differ.
        let lines = ScrollDocument(width: 112, height: 500, style: .lines, seed: 33)
        #expect(try estimate(lines, height: 100, from: 12, to: 27) == .moved(15))
        #expect(try estimate(lines, height: 100, from: 27, to: 12) == .moved(-15))
    }

    @Test("a distance is never off by a row: it is found, or it is refused")
    func neverOffByARow() throws {
        var total = 0
        var found = 0
        for style in [ScrollDocument.Style.lines, .text] {
            for height in [60, 100, 150] {
                for seed in 1...3 {
                    let page = ScrollDocument(
                        width: 112, height: 1_200, style: style, seed: UInt64(seed))
                    var random = ScrollRandom(seed: UInt64(seed * 7_919 + height))
                    for _ in 0..<30 {
                        let first = Int.random(in: 0..<900, using: &random)
                        let distance = Int.random(in: 1...(height * 3 / 4), using: &random)
                        let result = try estimate(
                            page, height: height, from: first, to: first + distance)
                        total += 1
                        switch result {
                        case .moved(let moved) where moved == distance: found += 1
                        case .unmatched: break
                        default:
                            Issue.record("\(style) at \(first), \(distance) rows: \(result)")
                        }
                    }
                }
            }
        }
        // Refusing everything would be no answer.
        #expect(found * 100 >= total * 85)
    }

    // MARK: At the edge of what the frames have in common

    /// The frame of a window of `height` rows of `page` at `top`, with noise that is different in
    /// each frame and, if asked for, a side bar that does not move and a highlight that stays
    /// where it is.
    private func frame(
        of page: [[UInt8]], at top: Int, height: Int, noise: UInt64, spoiled: Bool = false,
        sideBar: [[UInt8]] = []
    ) -> ScrollProbe {
        var random = ScrollRandom(seed: noise)
        var rows = Array(page[top..<top + height])
        if spoiled {
            for row in 0..<height {
                for column in 0..<24 { rows[row][column] = sideBar[row][column] }
            }
            for row in height / 3..<height / 3 + 12 {
                for column in 40..<70 { rows[row][column] = 90 }
            }
        }
        for row in 0..<height {
            for column in 0..<rows[row].count {
                let value = Int(rows[row][column]) + Int.random(in: -3...3, using: &random)
                rows[row][column] = UInt8(max(0, min(255, value)))
            }
        }
        return ScrollProbe(rows: rows)
    }

    /// The gray values of the rows of `page`, which has one value per pixel in four bytes.
    private func gray(_ page: ScrollDocument) -> [[UInt8]] {
        (0..<page.height).map { y in
            let row = page.row(y)
            return stride(from: 0, to: row.count, by: 4).map { row[$0] }
        }
    }

    private let width = 96

    @Test("a neighbor that no group of columns has the rows to compare is not ignored")
    func noGroupHasTheRows() {
        // Windows of 60 rows that are 47 rows apart have 13 rows in common, too few for any group
        // of columns to say anything, while 46 rows apart is enough. The page moved by 47 rows, and
        // 46 is the best of what could be looked at: it would win, and it is a row off.
        let lines = gray(ScrollDocument(width: width, height: 3_000, style: .lines, seed: 4))
        let later = frame(of: lines, at: 1_151 + 47, height: 60, noise: 44)
        let earlier = frame(of: lines, at: 1_151, height: 60, noise: 43)
        let result = estimator.estimate(
            from: later, to: earlier, bands: ScrollBands.between(later, earlier))
        #expect(result == .moved(-47) || result == .unmatched(.ambiguous))
    }

    @Test("a neighbor that fewer groups of columns could compare is not left out for the wrong one")
    func fewerGroupsHaveTheRows() {
        // The same windows with a side bar, a highlight and noise. At 46 rows apart all three
        // groups of columns have rows enough to compare, and the middle score counts. At 47 only
        // two have, and the worse of two counts, which the side bar spoils: 46 would win by
        // default.
        let lines = gray(ScrollDocument(width: width, height: 3_000, style: .lines, seed: 4))
        let sideBar = gray(ScrollDocument(width: width, height: 400, seed: 77))
        let later = frame(
            of: lines, at: 141 + 47, height: 60, noise: 101, spoiled: true, sideBar: sideBar)
        let earlier = frame(
            of: lines, at: 141, height: 60, noise: 100, spoiled: true, sideBar: sideBar)
        let result = estimator.estimate(
            from: later, to: earlier, bands: ScrollBands.between(later, earlier))
        #expect(result == .moved(-47) || result == .unmatched(.ambiguous))
    }

    // MARK: A page that hardly tells a distance from its neighbor

    /// `height` rows of stripes down the page, with a ramp along it: a row is almost the same as
    /// the one next to it.
    private func ramp(height: Int) -> [[UInt8]] {
        (0..<height).map { y in
            (0..<width).map { column -> UInt8 in
                let stripe: Int = column / 3 % 2 * 100
                return UInt8(20 + stripe + y / 2 % 100)
            }
        }
    }

    @Test("a distance that the one next to it fits almost as well is not used")
    func neighborThatFitsAlmostAsWell() {
        // With a side bar, a highlight and noise, the right distance and the ones next to it differ
        // by less than the noise does. The best of them is a row or more off, and the page cannot
        // say so.
        let page = ramp(height: 900)
        let sideBar = gray(ScrollDocument(width: width, height: 400, seed: 77))
        // (window height, first row, distance, noise of the first frame)
        for (height, first, distance, noise) in [(60, 598, 14, 40), (100, 616, 48, 103)] {
            let before = frame(
                of: page, at: first, height: height, noise: UInt64(noise), spoiled: true,
                sideBar: sideBar)
            let after = frame(
                of: page, at: first + distance, height: height, noise: UInt64(noise + 1),
                spoiled: true, sideBar: sideBar)
            let result = estimator.estimate(
                from: before, to: after, bands: ScrollBands.between(before, after))
            #expect(result == .moved(distance) || result == .unmatched(.ambiguous))
        }
    }

    // MARK: The edge of the search

    @Test("the distances next to one at the edge of what the frames share can be asked about")
    func edgeOfTheSearch() throws {
        // If one row is enough for a group to have a say, the best distances of the search are at
        // the very edge, where the frames have a row in common, and the ones next to them have none.
        var estimator = ScrollShiftEstimator()
        estimator.minimumVotes = 1
        let scene = ScrollScene(page: ScrollDocument(width: 112, height: 600, seed: 5), height: 60)
        for first in stride(from: 0, to: 300, by: 20) {
            let before = try #require(ScrollProbe(scene.frame(at: first)))
            let after = try #require(ScrollProbe(scene.frame(at: first + 25)))
            _ = estimator.estimate(
                from: before, to: after, bands: ScrollBands.between(before, after))
            _ = estimator.estimate(
                from: after, to: before, bands: ScrollBands.between(after, before))
        }
    }
}
