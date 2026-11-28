import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollProbeTests {
    @Test("a probe has a row for every row of the frame and at most 96 columns")
    func wideFrame() throws {
        let page = ScrollDocument(width: 400, height: 50)
        let probe = try #require(ScrollProbe(page.image(0..<50)))
        #expect(probe.height == 50)
        #expect(probe.width == 96)
        #expect(probe.pixels.count == 96 * 50)
    }

    @Test("a frame that is narrower than the probe gets a column for every pixel it keeps")
    func narrowFrame() throws {
        let page = ScrollDocument(width: 40, height: 30)
        let probe = try #require(ScrollProbe(page.image(0..<30)))
        // The right 5 pixels (an eighth of the frame) are left out, see `edgeIsLeftOut`.
        #expect(probe.width == 35)
        #expect(probe.height == 30)
    }

    @Test("the edge of the frame, where a scroll bar may be, is left out")
    func edgeIsLeftOut() throws {
        // 112 pixels wide: the right 14 are left out, and all of them are dark, so a smoothing that
        // reaches over the edge would darken the last columns of the probe.
        var bytes = [UInt8](repeating: 255, count: 112 * 20 * 4)
        for row in 0..<20 {
            for column in 98..<112 {
                let offset = (row * 112 + column) * 4
                bytes[offset] = 0
                bytes[offset + 1] = 0
                bytes[offset + 2] = 0
            }
        }
        let probe = try #require(
            ScrollProbe(ScrollPicture.image(bytes: bytes, width: 112, height: 20)))
        #expect(probe.pixels.allSatisfy { $0 >= 253 })
    }

    @Test("the same row of the page gives the same probe row, wherever it is in the frame")
    func rowsAreExactAfterAShift() throws {
        let page = ScrollDocument(width: 112, height: 400)
        let high = try #require(ScrollProbe(page.image(0..<120)))
        let low = try #require(ScrollProbe(page.image(37..<157)))
        for row in 0..<(120 - 37) {
            #expect(Array(high.row(row + 37)) == Array(low.row(row)))
        }
    }

    @Test("a white frame gives a white probe and a black frame a black one")
    func extremes() throws {
        let white = [UInt8](repeating: 255, count: 64 * 10 * 4)
        var black = white
        for index in stride(from: 0, to: black.count, by: 4) {
            black[index] = 0
            black[index + 1] = 0
            black[index + 2] = 0
        }
        let light = try #require(
            ScrollProbe(ScrollPicture.image(bytes: white, width: 64, height: 10)))
        let dark = try #require(
            ScrollProbe(ScrollPicture.image(bytes: black, width: 64, height: 10)))
        #expect(light.pixels.allSatisfy { $0 >= 253 })
        #expect(dark.pixels.allSatisfy { $0 <= 2 })
    }

    @Test("a brighter part of the frame gives larger numbers")
    func brightness() throws {
        // Left half dark gray, right half light gray, in a frame without a margin to speak of.
        var bytes = [UInt8](repeating: 255, count: 64 * 4 * 4)
        for row in 0..<4 {
            for column in 0..<64 {
                let offset = (row * 64 + column) * 4
                let value: UInt8 = column < 28 ? 60 : 200
                bytes[offset] = value
                bytes[offset + 1] = value
                bytes[offset + 2] = value
            }
        }
        let probe = try #require(
            ScrollProbe(ScrollPicture.image(bytes: bytes, width: 64, height: 4)))
        let first = Int(probe.pixels[0])
        let last = Int(probe.pixels[probe.width - 1])
        #expect(first < 100)
        #expect(last > 160)
    }

    @Test("a probe made from numbers keeps them")
    func fromNumbers() {
        let probe = ScrollProbe(width: 3, height: 2, pixels: [1, 2, 3, 4, 5, 6])
        #expect(Array(probe.row(0)) == [1, 2, 3])
        #expect(Array(probe.row(1)) == [4, 5, 6])
        #expect(Array(ScrollProbe(rows: [[1, 2, 3], [4, 5, 6]]).pixels) == [1, 2, 3, 4, 5, 6])
    }
}

extension ScrollProbe {
    /// A probe made of rows of numbers, for tests that want to say exactly what is in it.
    init(rows: [[UInt8]]) {
        self.init(width: rows[0].count, height: rows.count, pixels: rows.flatMap { $0 })
    }

    /// A probe whose rows are each one value all the way across, four columns wide.
    init(rowValues: [UInt8]) {
        self.init(rows: rowValues.map { [UInt8](repeating: $0, count: 4) })
    }
}
