import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollShiftEstimatorTests {
    private let estimator = ScrollShiftEstimator()
    private let page = ScrollDocument(width: 112, height: 700)

    /// The probe of the frame that shows `height` rows of `page` from `top` on.
    private func probe(_ page: ScrollDocument, _ top: Int, height: Int = 120) throws -> ScrollProbe
    {
        try #require(ScrollProbe(page.image(top..<top + height)))
    }

    private func estimate(
        _ page: ScrollDocument, from first: Int, to second: Int, bands: ScrollBands = .none
    ) throws -> ScrollShift {
        estimator.estimate(
            from: try probe(page, first), to: try probe(page, second), bands: bands)
    }

    // MARK: Plain scrolling

    @Test("two frames that are the same did not move")
    func sameFrame() throws {
        #expect(try estimate(page, from: 50, to: 50) == .unchanged)
    }

    @Test("a page that moved down is found, also when it moved by one or two rows")
    func movedDown() throws {
        for distance in [1, 2, 3, 5, 30, 59, 70] {
            #expect(try estimate(page, from: 100, to: 100 + distance) == .moved(distance))
        }
    }

    @Test("a page that moved up is found as a negative distance")
    func movedUp() throws {
        for distance in [1, 2, 30, 70] {
            #expect(try estimate(page, from: 200, to: 200 - distance) == .moved(-distance))
        }
    }

    @Test("a distance that leaves too little of the frame in common is not guessed")
    func distanceTooLarge() throws {
        let result = try estimate(page, from: 0, to: 112)
        #expect(result == .unmatched(.noMatch) || result == .unmatched(.tooLittleDetail))
    }

    @Test("a distance is found exactly or not at all, never wrongly")
    func neverWrong() throws {
        try checkRandomDistances(ScrollDocument(width: 112, height: 1_500, seed: 7), seed: 99)
    }

    @Test("rows that are alike, in lines of text, do not make the distance less exact")
    func linesOfText() throws {
        try checkRandomDistances(
            ScrollDocument(width: 112, height: 1_500, style: .lines, seed: 8), seed: 100)
    }

    @Test("a distance of a few rows in lines of text is not taken for no movement")
    func smallDistancesInLines() throws {
        let lines = ScrollDocument(width: 112, height: 700, style: .lines, seed: 8)
        for distance in [1, 2, 3, 4, 7] {
            #expect(try estimate(lines, from: 200, to: 200 + distance) == .moved(distance))
            #expect(try estimate(lines, from: 200, to: 200 - distance) == .moved(-distance))
        }
    }

    @Test("a soft page, whose rows are almost the same as the rows next to them, is put together")
    func softPage() {
        // Stripes that get one gray level lighter every two rows: a distance that is off by one
        // or two rows fits almost as well as the right one, and is not another answer.
        let rows: [[UInt8]] = (0..<260).map { row in
            (0..<36).map { column -> UInt8 in
                let stripe: Int = column / 3 % 2 * 100
                return UInt8(20 + stripe + row / 2)
            }
        }
        func probe(_ top: Int) -> ScrollProbe {
            ScrollProbe(rows: Array(rows[top..<top + 120]))
        }
        for distance in [7, 30, -25, 40] {
            #expect(
                estimator.estimate(from: probe(100), to: probe(100 + distance), bands: .none)
                    == .moved(distance))
        }
    }

    private func checkRandomDistances(_ page: ScrollDocument, seed: UInt64) throws {
        var random = ScrollRandom(seed: seed)
        var foundCount = 0
        for _ in 0..<40 {
            let first = Int.random(in: 130..<1_200, using: &random)
            let distance = Int.random(in: -115...115, using: &random)
            let result = try estimate(page, from: first, to: first + distance)
            if distance == 0 {
                #expect(result == .unchanged)
            } else if case .moved(let found) = result {
                #expect(found == distance)
                foundCount += 1
            } else if abs(distance) <= 70 {
                Issue.record("a distance of \(distance) rows was not found: \(result)")
            }
        }
        #expect(foundCount > 20)
    }

    // MARK: Things that do not scroll with the page

    @Test("a bar at the top and a bar at the bottom are left out when the bands say so")
    func bars() throws {
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        let stuck = ScrollProbe(
            width: first.width, height: first.height,
            pixels: Array(first.pixels[..<(20 * first.width)])
                + Array(second.pixels[(20 * first.width)..<(105 * first.width)])
                + Array(first.pixels[(105 * first.width)...]))
        let bands = ScrollBands.between(first, stuck)
        #expect(bands == ScrollBands(top: 20, bottom: 15))
        #expect(estimator.estimate(from: first, to: stuck, bands: bands) == .moved(30))
    }

    @Test("a part of the frame that stays where it is, a side bar, does not decide")
    func sideBar() throws {
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        var pixels = second.pixels
        for row in 0..<second.height {
            for column in 0..<30 {
                pixels[row * second.width + column] = first.pixels[row * first.width + column]
            }
        }
        let stuck = ScrollProbe(width: second.width, height: second.height, pixels: pixels)
        #expect(estimator.estimate(from: first, to: stuck, bands: .none) == .moved(30))
    }

    @Test("a side bar that is as wide as a third of the frame does not decide either")
    func wideSideBar() throws {
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        var pixels = second.pixels
        // The first of the three groups of columns that the search is made of.
        for row in 0..<second.height {
            for column in 0..<second.width / 3 {
                pixels[row * second.width + column] = first.pixels[row * first.width + column]
            }
        }
        let stuck = ScrollProbe(width: second.width, height: second.height, pixels: pixels)
        #expect(estimator.estimate(from: first, to: stuck, bands: .none) == .moved(30))
    }

    @Test("a part of the frame that changes by itself, a video, does not decide")
    func animatedPart() throws {
        var random = ScrollRandom(seed: 5)
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        var firstPixels = first.pixels
        var secondPixels = second.pixels
        for row in 10..<45 {
            for column in 35..<60 {
                firstPixels[row * first.width + column] = UInt8.random(in: 0...255, using: &random)
                secondPixels[row * first.width + column] = UInt8.random(in: 0...255, using: &random)
            }
        }
        let before = ScrollProbe(width: first.width, height: first.height, pixels: firstPixels)
        let after = ScrollProbe(width: first.width, height: first.height, pixels: secondPixels)
        #expect(estimator.estimate(from: before, to: after, bands: .none) == .moved(30))
    }

    @Test("with only two parts of the frame to compare, a spoiled one means that it does not fit")
    func halfTheFrameSpoiled() throws {
        var random = ScrollRandom(seed: 6)
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        var firstPixels = first.pixels
        var secondPixels = second.pixels
        let third = first.width / 3
        for row in 0..<first.height {
            // Plain white in the first third: nothing in it to compare. Noise that is different in
            // every frame in the second.
            for column in 0..<third {
                firstPixels[row * first.width + column] = 255
                secondPixels[row * first.width + column] = 255
            }
            for column in third..<2 * third {
                firstPixels[row * first.width + column] = UInt8.random(in: 0...255, using: &random)
                secondPixels[row * first.width + column] = UInt8.random(in: 0...255, using: &random)
            }
        }
        let before = ScrollProbe(width: first.width, height: first.height, pixels: firstPixels)
        let after = ScrollProbe(width: first.width, height: first.height, pixels: secondPixels)
        #expect(
            estimator.estimate(from: before, to: after, bands: .none) == .unmatched(.noMatch))
    }

    @Test("rows that changed by themselves do not decide between distances")
    func changedRowsDoNotDecide() {
        // A page that almost repeats itself every ten rows: the same ten rows with noise on every
        // pixel, so that a distance that is whole periods off fits fairly well and the right one
        // fits exactly.
        var random = ScrollRandom(seed: 21)
        let base = (0..<10).map { _ in
            (0..<36).map { _ in Int.random(in: 40...215, using: &random) }
        }
        let rows: [[UInt8]] = (0..<200).map { row in
            base[row % 10].map { UInt8($0 + Int.random(in: -18...18, using: &random)) }
        }
        // The page moved by 30 rows, and 30 rows of the second frame were drawn in other colors.
        var moved = Array(rows[30..<150])
        for row in 60..<90 { moved[row] = moved[row].map { 255 - $0 } }
        #expect(
            estimator.estimate(
                from: ScrollProbe(rows: Array(rows[0..<120])), to: ScrollProbe(rows: moved),
                bands: .none) == .moved(30))
    }

    @Test("a highlight under the mouse, at the same place in both frames, does not decide")
    func highlight() throws {
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        var firstPixels = first.pixels
        var secondPixels = second.pixels
        for row in 40..<54 {
            for column in 0..<48 {
                firstPixels[row * first.width + column] = 90
                secondPixels[row * first.width + column] = 90
            }
        }
        let before = ScrollProbe(width: first.width, height: first.height, pixels: firstPixels)
        let after = ScrollProbe(width: first.width, height: first.height, pixels: secondPixels)
        #expect(estimator.estimate(from: before, to: after, bands: .none) == .moved(30))
    }

    @Test("small differences in the pixels, from compression, do not matter")
    func noise() throws {
        var random = ScrollRandom(seed: 11)
        let first = try probe(page, 100)
        let second = try probe(page, 130)
        let blurred = second.pixels.map { value -> UInt8 in
            let delta = Int.random(in: -3...3, using: &random)
            return UInt8(max(0, min(255, Int(value) + delta)))
        }
        let after = ScrollProbe(width: second.width, height: second.height, pixels: blurred)
        #expect(estimator.estimate(from: first, to: after, bands: .none) == .moved(30))
    }

    @Test("a frame that is the same but for a little noise everywhere is no movement")
    func noiseAtRest() throws {
        var random = ScrollRandom(seed: 12)
        let first = try probe(page, 100)
        let blurred = first.pixels.map { value -> UInt8 in
            let delta = Int.random(in: -3...3, using: &random)
            return UInt8(max(0, min(255, Int(value) + delta)))
        }
        let after = ScrollProbe(width: first.width, height: first.height, pixels: blurred)
        #expect(estimator.estimate(from: first, to: after, bands: .none) == .unchanged)
    }

    // MARK: Pages that cannot be told

    @Test("a frame that has nothing in it that stands out is not guessed")
    func noDetail() throws {
        let blank = ScrollDocument(width: 112, height: 300, style: .blank)
        let text = ScrollDocument(width: 112, height: 300)
        #expect(
            estimator.estimate(
                from: try probe(blank, 0), to: try probe(text, 0), bands: .none)
                == .unmatched(.tooLittleDetail))
        #expect(
            estimator.estimate(
                from: try probe(blank, 0), to: try probe(blank, 0), bands: .none) == .unchanged)
    }

    @Test("a page that is flat in both frames and a little different is moved by nothing")
    func nearlyBlank() throws {
        let flat = ScrollProbe(rowValues: [UInt8](repeating: 250, count: 120))
        let slightly = ScrollProbe(rowValues: [UInt8](repeating: 251, count: 120))
        #expect(estimator.estimate(from: flat, to: slightly, bands: .none) == .unchanged)
    }

    @Test("a frame with only a few lines in it has too little to go by")
    func fewLines() throws {
        var pixels = [UInt8](repeating: 255, count: 96 * 120)
        var random = ScrollRandom(seed: 3)
        for row in [10, 11, 12, 13, 14] {
            for column in 0..<96 {
                pixels[row * 96 + column] = UInt8.random(in: 0...255, using: &random)
            }
        }
        var moved = [UInt8](repeating: 255, count: 96 * 120)
        for row in [4, 5, 6, 7, 8] {
            for column in 0..<96 {
                moved[row * 96 + column] = pixels[(row + 6) * 96 + column]
            }
        }
        let first = ScrollProbe(width: 96, height: 120, pixels: pixels)
        let second = ScrollProbe(width: 96, height: 120, pixels: moved)
        #expect(
            estimator.estimate(from: first, to: second, bands: .none)
                == .unmatched(.tooLittleDetail))
    }

    @Test("a page that repeats itself is ambiguous: the answer might be any of the repeats")
    func repeatedContent() throws {
        let repeating = ScrollDocument(width: 112, height: 400, style: .repeating(period: 20))
        #expect(
            try estimate(repeating, from: 100, to: 107) == .unmatched(.ambiguous))
        // A whole period is the same frame, and so it is no movement.
        #expect(try estimate(repeating, from: 100, to: 120) == .unchanged)
    }

    @Test("a page that repeats itself and stands still did not move, also when a row changed")
    func repeatedFrameThatChangedALittle() throws {
        let repeating = ScrollDocument(width: 112, height: 400, style: .repeating(period: 20))
        let first = try probe(repeating, 100)
        // One row is nothing like it was, as a line is where a caret blinks.
        var pixels = first.pixels
        for column in 0..<first.width {
            pixels[60 * first.width + column] = 255 - pixels[60 * first.width + column]
        }
        let second = ScrollProbe(width: first.width, height: first.height, pixels: pixels)
        #expect(estimator.estimate(from: first, to: second, bands: .none) == .unchanged)
    }

    @Test("two frames that have nothing to do with each other do not match")
    func unrelatedFrames() throws {
        let other = ScrollDocument(width: 112, height: 700, seed: 1_234)
        #expect(
            estimator.estimate(
                from: try probe(page, 100), to: try probe(other, 100), bands: .none)
                == .unmatched(.noMatch))
    }

    @Test("frames of different sizes do not match")
    func differentSizes() throws {
        let tall = try probe(page, 100, height: 140)
        let short = try probe(page, 100, height: 120)
        #expect(
            estimator.estimate(from: tall, to: short, bands: .none) == .unmatched(.differentSize))
    }

    @Test("bands that leave almost nothing of the frame leave nothing to go by")
    func bandsLeaveNothing() throws {
        let first = try probe(page, 100)
        let second = try probe(page, 110)
        #expect(
            estimator.estimate(from: first, to: second, bands: ScrollBands(top: 60, bottom: 50))
                == .unmatched(.tooLittleDetail))
    }
}
