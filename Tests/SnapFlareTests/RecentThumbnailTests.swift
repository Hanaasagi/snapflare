import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@Suite("RecentThumbnail")
struct RecentThumbnailTests {
    @Test("the long side of a thumbnail is 720 pixels")
    func longSideIsTheProductLimit() {
        #expect(RecentThumbnail.longSide == 720)
    }

    @Test(
        "a screenshot larger than the limit is scaled down so its longer side is 720 pixels",
        arguments: [
            (3024, 1964, 720, 468),  // a 14-inch laptop screen
            (5120, 2880, 720, 405),  // a 5K display
            (1000, 4000, 180, 720),  // taller than wide
            (3600, 1000, 720, 200),  // far wider than tall
            (5000, 3, 720, 1),  // a sliver keeps at least one pixel
            (3, 5000, 1, 720),  // and so does a tall one
            (1964, 3024, 468, 720),  // 467.6 rounds up, in the width as well as in the height
        ])
    func largeImageIsScaledDown(
        width: Int, height: Int, expectedWidth: Int, expectedHeight: Int
    ) throws {
        let thumbnail = try #require(
            RecentThumbnail.make(from: TestImages.redBlue(width: width, height: height)))
        #expect(thumbnail.width == expectedWidth)
        #expect(thumbnail.height == expectedHeight)
    }

    @Test(
        "a screenshot that already fits keeps its size",
        arguments: [(400, 300), (720, 450), (450, 720), (720, 720), (1, 1)])
    func smallImageIsNotEnlarged(width: Int, height: Int) throws {
        let thumbnail = try #require(
            RecentThumbnail.make(from: TestImages.redBlue(width: width, height: height)))
        #expect(thumbnail.width == width)
        #expect(thumbnail.height == height)
    }

    @Test("the colors survive scaling, encoding and decoding")
    func colorsSurviveTheRoundTrip() throws {
        let source = TestImages.redBlue(width: 2000, height: 1000)
        let thumbnail = try #require(RecentThumbnail.make(from: source))
        let data = try #require(RecentThumbnail.encode(thumbnail))
        let decoded = try #require(RecentThumbnail.decode(data))

        #expect(decoded.width == 720)
        #expect(decoded.height == 360)
        #expect(TestPNG.samples(of: decoded, x: 10, y: 180) == [255, 0, 0, 255])
        #expect(TestPNG.samples(of: decoded, x: 710, y: 180) == [0, 0, 255, 255])
    }

    @Test("the color profile of the screenshot is kept", arguments: [false, true])
    func colorProfileIsKept(displayP3: Bool) throws {
        let source = TestImages.redBlue(width: 1600, height: 900, displayP3: displayP3)
        let thumbnail = try #require(RecentThumbnail.make(from: source))
        let data = try #require(RecentThumbnail.encode(thumbnail))
        let decoded = try #require(RecentThumbnail.decode(data))

        #expect(thumbnail.colorSpace?.name == source.colorSpace?.name)
        #expect(decoded.colorSpace?.name == source.colorSpace?.name)
    }

    @Test("a color space that 8-bit bitmaps cannot use falls back to sRGB")
    func unusableColorSpaceFallsBackToSRGB() throws {
        // An HDR screenshot lives in an extended-range space with 16-bit floating point samples.
        // An 8-bit bitmap cannot be made in that space.
        let extended = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let floatInfo =
            CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
            | CGImageByteOrderInfo.order16Little.rawValue
        let hdr = try #require(
            CGContext(
                data: nil, width: 1500, height: 900, bitsPerComponent: 16, bytesPerRow: 0,
                space: extended, bitmapInfo: floatInfo)?.makeImage())
        let thumbnail = try #require(RecentThumbnail.make(from: hdr))

        #expect(thumbnail.width == 720)
        #expect(thumbnail.height == 432)
        #expect(thumbnail.colorSpace?.name == CGColorSpace(name: CGColorSpace.sRGB)?.name)
    }

    @Test("a thumbnail is encoded as a PNG file")
    func encodedThumbnailIsAPNG() throws {
        let thumbnail = try #require(
            RecentThumbnail.make(from: TestImages.redBlue(width: 800, height: 500)))
        let data = try #require(RecentThumbnail.encode(thumbnail))
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
    }

    @Test("bytes that are not an image do not decode")
    func garbageDoesNotDecode() {
        #expect(RecentThumbnail.decode(Data("this is not a PNG file".utf8)) == nil)
        #expect(RecentThumbnail.decode(Data()) == nil)
    }

    // MARK: - Looking at a file without decoding it

    @Test("a file that is a PNG has an image, and a file that is not does not")
    func hasImageTellsImagesFromOtherFiles() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let png = folder.url.appendingPathComponent("thumbnail.png")
        let text = folder.url.appendingPathComponent("text.png")
        let empty = folder.url.appendingPathComponent("empty.png")
        try RecentFixtures.thumbnailPNG.write(to: png)
        try Data("this is not a PNG file".utf8).write(to: text)
        try Data().write(to: empty)

        #expect(RecentThumbnail.hasImage(at: png))
        #expect(!RecentThumbnail.hasImage(at: text))
        #expect(!RecentThumbnail.hasImage(at: empty))
        #expect(!RecentThumbnail.hasImage(at: folder.url.appendingPathComponent("missing.png")))
    }
}
