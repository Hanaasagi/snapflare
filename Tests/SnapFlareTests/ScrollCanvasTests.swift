import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollCanvasTests {
    /// A page of 40 pixels width, so that the pictures are small; the chunks of the canvas are 16
    /// rows high, so that the pictures cross several of them.
    private let page = ScrollDocument(width: 40, height: 200)

    private func canvas(chunkHeight: Int = 16) throws -> ScrollCanvas {
        try #require(ScrollCanvas(width: 40, chunkHeight: chunkHeight, colorSpace: nil))
    }

    private func bytes(of image: CGImage?) throws -> [UInt8] {
        ScrollPicture.bytes(of: try #require(image))
    }

    private func colorSpaceName(of image: CGImage) -> String? {
        image.colorSpace?.name as String?
    }

    @Test("rows that were written come back the way they were, also across the chunks")
    func writeAndRead() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<50), rows: 0..<50, to: 0)
        let image = try #require(canvas.finishImage(height: 50, footer: nil))
        #expect(image.width == 40)
        #expect(image.height == 50)
        #expect(try bytes(of: image) == page.bytes(0..<50))
    }

    @Test("a part of a picture is written where it is told to")
    func writePart() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<30), rows: 0..<30, to: 0)
        // The frame shows the page from row 10, and only its rows 20 to 40 are new.
        canvas.write(page.image(10..<50), rows: 20..<40, to: 30)
        let image = try #require(canvas.finishImage(height: 50, footer: nil))
        #expect(try bytes(of: image) == page.bytes(0..<50))
    }

    @Test("a row that is written again is replaced")
    func overwrite() throws {
        let canvas = try canvas()
        let other = ScrollDocument(width: 40, height: 200, seed: 77)
        canvas.write(page.image(0..<40), rows: 0..<40, to: 0)
        canvas.write(other.image(100..<120), rows: 0..<20, to: 10)
        let image = try #require(canvas.finishImage(height: 40, footer: nil))
        let expected =
            page.bytes(0..<10) + other.bytes(100..<120) + page.bytes(30..<40)
        #expect(try bytes(of: image) == expected)
    }

    @Test("rows that are written replace what was there, also when they are see-through")
    func seeThrough() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<20), rows: 0..<20, to: 0)
        // Half transparent gray, premultiplied: blended with the page it would be another color.
        let pixel: [UInt8] = [64, 64, 64, 128]
        let faint = ScrollPicture.image(
            bytes: Array([[UInt8]](repeating: pixel, count: 40 * 10).joined()), width: 40,
            height: 10)
        canvas.write(faint, rows: 0..<10, to: 5)
        let image = try #require(canvas.finishImage(height: 20, footer: nil))
        #expect(
            try bytes(of: image)
                == page.bytes(0..<5) + ScrollPicture.bytes(of: faint) + page.bytes(15..<20))
    }

    @Test("a copy of some rows is a picture of its own")
    func copyRows() throws {
        let canvas = try canvas()
        let copy = try #require(canvas.copy(5..<25, of: page.image(0..<40)))
        #expect(copy.height == 20)
        #expect(try bytes(of: copy) == page.bytes(5..<25))
    }

    @Test("the picture gets the rows kept aside, the footer, at the bottom")
    func footer() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<60), rows: 0..<60, to: 0)
        let footer = try #require(canvas.copy(100..<115, of: page.image(0..<120)))
        let image = try #require(canvas.finishImage(height: 45, footer: footer))
        #expect(image.height == 60)
        #expect(try bytes(of: image) == page.bytes(0..<45) + page.bytes(100..<115))
    }

    // MARK: Upside down

    @Test("rows written upside down come back the right way up when the picture is finished so")
    func upsideDownRoundTrip() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<50), rows: 0..<50, to: 0, upsideDown: true)
        let image = try #require(canvas.finishImage(height: 50, footer: nil, upsideDown: true))
        #expect(try bytes(of: image) == page.bytes(0..<50))
    }

    @Test("a picture is built upwards from the bottom of the page, a frame after the other")
    func upsideDownFrames() throws {
        let canvas = try canvas()
        // The first frame shows the page from row 60, and the one above it from row 20: the rows
        // nearest to the bottom of the page come first.
        canvas.write(page.image(60..<100), rows: 0..<40, to: 0, upsideDown: true)
        canvas.write(page.image(20..<60), rows: 0..<40, to: 40, upsideDown: true)
        let image = try #require(canvas.finishImage(height: 80, footer: nil, upsideDown: true))
        #expect(try bytes(of: image) == page.bytes(20..<100))
    }

    @Test("a part of a frame that is written upside down goes to the rows it is told to")
    func upsideDownPart() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<60), rows: 10..<50, to: 5, upsideDown: true)
        let image = try #require(canvas.finishImage(height: 45, footer: nil, upsideDown: true))
        // Rows 10 to 50 of the frame, in the 40 rows above the 5 that nothing was written to.
        let empty = [UInt8](repeating: 0, count: 5 * 40 * 4)
        #expect(try bytes(of: image) == page.bytes(10..<50) + empty)
    }

    @Test("the footer of a picture that is upside down is at the top of it, the way it is")
    func upsideDownFooter() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<60), rows: 0..<60, to: 0, upsideDown: true)
        let footer = try #require(canvas.copy(100..<115, of: page.image(0..<120)))
        let image = try #require(canvas.finishImage(height: 45, footer: footer, upsideDown: true))
        #expect(image.height == 60)
        #expect(try bytes(of: image) == page.bytes(100..<115) + page.bytes(15..<60))
    }

    @Test("a height that is not a whole number of chunks, upside down")
    func upsideDownHeights() throws {
        for height in [1, 15, 16, 17, 32, 33] {
            let canvas = try canvas()
            canvas.write(page.image(0..<40), rows: 0..<40, to: 0, upsideDown: true)
            let image = try #require(
                canvas.finishImage(height: height, footer: nil, upsideDown: true))
            #expect(image.height == height)
            #expect(try bytes(of: image) == page.bytes((40 - height)..<40))
        }
    }

    @Test("a height that is not a whole number of chunks, and a chunk that is just full")
    func heights() throws {
        for height in [1, 15, 16, 17, 32, 33] {
            let canvas = try canvas()
            canvas.write(page.image(0..<40), rows: 0..<40, to: 0)
            let image = try #require(canvas.finishImage(height: height, footer: nil))
            #expect(image.height == height)
            #expect(try bytes(of: image) == page.bytes(0..<height))
        }
    }

    @Test("a picture with no rows is no picture")
    func noRows() throws {
        let canvas = try canvas()
        #expect(canvas.finishImage(height: 0, footer: nil) == nil)
    }

    @Test("a canvas that gave its picture away is empty again, also below the picture")
    func startingAgain() throws {
        let canvas = try canvas()
        canvas.write(page.image(0..<64), rows: 0..<64, to: 0)
        // Only the first 20 rows are in the picture: the chunks below are let go of with the rest.
        _ = try #require(canvas.finishImage(height: 20, footer: nil))
        canvas.write(page.image(100..<120), rows: 0..<20, to: 0)
        let image = try #require(canvas.finishImage(height: 64, footer: nil))
        let empty = [UInt8](repeating: 0, count: 44 * 40 * 4)
        #expect(try bytes(of: image) == page.bytes(100..<120) + empty)
    }

    @Test("pictures in a wide color space keep their color space and their colors")
    func colorSpace() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let canvas = try #require(ScrollCanvas(width: 40, chunkHeight: 16, colorSpace: space))
        let frame = page.image(0..<30)
        let tagged = try #require(
            CGContext(
                data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: ScrollPicture.bitmapInfo)
        )
        tagged.draw(frame, in: CGRect(x: 0, y: 0, width: 40, height: 30))
        let source = try #require(tagged.makeImage())
        canvas.write(source, rows: 0..<30, to: 0)
        let image = try #require(canvas.finishImage(height: 30, footer: nil))
        #expect(colorSpaceName(of: image) == (CGColorSpace.displayP3 as String))
        #expect(try bytes(of: image) == ScrollPicture.bytes(of: source))
    }

    @Test("a canvas that is not given a color space it can draw in uses sRGB")
    func fallbackColorSpace() throws {
        let gray = CGColorSpaceCreateDeviceGray()
        let canvas = try #require(ScrollCanvas(width: 40, chunkHeight: 16, colorSpace: gray))
        canvas.write(page.image(0..<20), rows: 0..<20, to: 0)
        let image = try #require(canvas.finishImage(height: 20, footer: nil))
        #expect(colorSpaceName(of: image) == (CGColorSpace.sRGB as String))
    }

    @Test("a canvas needs a width and a chunk height")
    func invalidSizes() {
        #expect(ScrollCanvas(width: 0, chunkHeight: 16, colorSpace: nil) == nil)
        #expect(ScrollCanvas(width: 40, chunkHeight: 0, colorSpace: nil) == nil)
    }
}
