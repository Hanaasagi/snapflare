import AppKit
import Testing
import os

@testable import SnapFlare

@MainActor
@Suite("PinPicture")
struct PinPictureTests {
    /// A screenshot of 3000 × 2000 pixels on a 2x display, so 1500 × 1000 points.
    private static func shot(width: Int = 3000, height: Int = 2000, scale: CGFloat = 2) -> Shot {
        Shot(image: TestImages.redBlue(width: width, height: height), scale: scale)
    }

    /// Records the sizes a decode was asked for, and answers with a picture of that size, or with
    /// one `answer` pixels across when it has one.
    private final class Decoder: Sendable {
        private let requests = OSAllocatedUnfairLock(initialState: [Int]())
        let succeeds: Bool
        let answer: Int?

        init(succeeds: Bool = true, answer: Int? = nil) {
            self.succeeds = succeeds
            self.answer = answer
        }

        var sizes: [Int] { requests.withLock { $0 } }

        func decode(_ png: EncodedPNG, maxPixelSize: Int) -> CGImage? {
            requests.withLock { $0.append(maxPixelSize) }
            guard succeeds else { return nil }
            let width = answer ?? maxPixelSize
            return TestImages.redBlue(width: width, height: width * 2 / 3)
        }
    }

    private func picture(
        shot: Shot = PinPictureTests.shot(), displaySize: CGSize = CGSize(width: 600, height: 400),
        decoder: Decoder = Decoder()
    ) -> PinPicture {
        PinPicture(
            shot: shot, png: EncodedPNG { Data("png".utf8) },
            capturedAt: Date(timeIntervalSince1970: 0),
            displaySize: displaySize, backingScale: 2,
            decode: { decoder.decode($0, maxPixelSize: $1) })
    }

    /// The color of a pixel in sRGB, which does not depend on how the pixels are stored.
    private func color(of image: CGImage, x: Int, y: Int) throws -> (red: CGFloat, blue: CGFloat) {
        let color = try #require(
            NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return (color.redComponent, color.blueComponent)
    }

    /// Waits until the background work, which can start more work when it is done, has finished.
    private func settle(_ picture: PinPicture) async {
        while let task = picture.refinement {
            await task.value
        }
    }

    // MARK: Sizes

    @Test("a pixel size is what a pin shows without stretching, in the shape of the screenshot")
    func pixelSize() {
        let original = CGSize(width: 3000, height: 2000)
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 600, height: 400), backingScale: 2, original: original)
                == CGSize(width: 1200, height: 800))
        // A pin of 100.3 points on a 2x display needs 201 pixels, not 200.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 100.3, height: 66.9), backingScale: 2,
                original: original) == CGSize(width: 201, height: 134))
        // Never more pixels than there are.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 4000, height: 2667), backingScale: 2, original: original)
                == original)
        // Never nothing.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 0.1, height: 0.1), backingScale: 1,
                original: CGSize(width: 10_000, height: 10)) == CGSize(width: 100, height: 1))
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 0.1, height: 0.1), backingScale: 1,
                original: CGSize(width: 10, height: 10)) == CGSize(width: 1, height: 1))
    }

    @Test("a pin that is stretched needs the pixels for its larger side, in either direction")
    func pixelSizeOfAStretchedPin() {
        let original = CGSize(width: 3000, height: 2000)
        // Tall and narrow: 600 pixels across would do, but 800 up and down need 1200 across.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 300, height: 400), backingScale: 2, original: original)
                == CGSize(width: 1200, height: 800))
        // Wide and low: the width is what counts.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 600, height: 100), backingScale: 2, original: original)
                == CGSize(width: 1200, height: 800))
        // And never more than the screenshot has.
        #expect(
            PinPicture.pixelSize(
                displaySize: CGSize(width: 300, height: 4000), backingScale: 2, original: original)
                == original)
    }

    @Test("a pin that is stretched taller asks for a larger picture than its width would")
    func stretchedPinGrowsThePicture() async {
        let decoder = Decoder()
        let picture = picture(decoder: decoder)
        // 600 × 400 points on a 2x display: 1200 × 800 pixels, as the picture is.
        #expect(picture.image.width == 1200)
        // Narrower and taller: 400 across and 600 up and down is 1200 pixels high, which takes
        // 1800 across at the shape of the screenshot, with a quarter to spare.
        picture.fit(displaySize: CGSize(width: 400, height: 600), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes == [2250])
    }

    @Test("the picture has the pixels the pin shows, and the size of the screenshot is its 100%")
    func initialPicture() {
        let picture = picture()
        #expect(picture.image.width == 1200)
        #expect(picture.image.height == 800)
        #expect(picture.imageSize == CGSize(width: 1500, height: 1000))
        #expect(picture.pixelCount == 3000 * 2000)
    }

    @Test("the picture keeps the colors of the screenshot, wide gamut included")
    func initialPictureKeepsTheColorSpace() throws {
        let wide = Shot(
            image: TestImages.redBlue(width: 600, height: 400, displayP3: true), scale: 2)
        let picture = picture(shot: wide, displaySize: CGSize(width: 150, height: 100))
        #expect(picture.image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
        let left = try color(of: picture.image, x: 5, y: 5)
        let right = try color(of: picture.image, x: picture.image.width - 5, y: 5)
        #expect(left.red > 0.8 && left.blue < 0.2)
        #expect(right.blue > 0.8 && right.red < 0.2)
    }

    @Test("the picture is a copy, so a crop of a large image does not keep the large image alive")
    func initialPictureIsACopy() {
        let source = Self.shot()
        let picture = picture(shot: source)
        #expect(picture.image !== source.image)
        // Even at the size of the original, which could be used as it is.
        let whole = self.picture(shot: source, displaySize: CGSize(width: 1500, height: 1000))
        #expect(whole.image !== source.image)
        #expect(whole.image.width == 3000)
    }

    @Test("a copy can be made see-through, for the picture that follows the pointer")
    func seeThroughCopy() throws {
        let source = TestImages.redBlue(width: 40, height: 20)
        let copy = try #require(PinPicture.copy(of: source, width: 20, height: 10, opacity: 0.5))
        #expect(copy.width == 20)
        let alpha = try #require(
            NSBitmapImageRep(cgImage: copy).colorAt(x: 5, y: 5)?.alphaComponent)
        #expect(abs(alpha - 0.5) < 0.02)
        let whole = try #require(PinPicture.copy(of: source, width: 20, height: 10))
        let opaque = try #require(
            NSBitmapImageRep(cgImage: whole).colorAt(x: 5, y: 5)?.alphaComponent)
        #expect(opaque == 1)
    }

    // MARK: Growing

    @Test("a pin that grows beyond its picture gets a larger one, with some to spare")
    func growingDecodesInTheBackground() async {
        let decoder = Decoder()
        let picture = picture(decoder: decoder)

        picture.fit(displaySize: CGSize(width: 900, height: 600), backingScale: 2)
        // 1800 pixels are needed, and a quarter more is made.
        #expect(picture.image.width == 1200)
        await settle(picture)
        #expect(decoder.sizes == [2250])
        #expect(picture.image.width == 2250)
        #expect(picture.refinement == nil)
    }

    @Test("a pin that stays within its picture, or shrinks, decodes nothing")
    func smallerPinsKeepTheirPicture() async {
        let decoder = Decoder()
        let picture = picture(decoder: decoder)

        picture.fit(displaySize: CGSize(width: 600, height: 400), backingScale: 2)
        picture.fit(displaySize: CGSize(width: 300, height: 200), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes == [])
        #expect(picture.image.width == 1200)
    }

    @Test("many resizes in a row make one decode at a time, and end with enough pixels")
    func resizesAreCoalesced() async {
        let decoder = Decoder()
        let picture = picture(decoder: decoder)

        picture.fit(displaySize: CGSize(width: 900, height: 600), backingScale: 2)
        picture.fit(displaySize: CGSize(width: 1100, height: 733), backingScale: 2)
        picture.fit(displaySize: CGSize(width: 1400, height: 933), backingScale: 2)
        await settle(picture)

        // The first one was for the first size. When it was done, the pin had outgrown it, and the
        // second one, as large as the screenshot allows, was made for the last size.
        #expect(decoder.sizes == [2250, 3000])
        #expect(picture.image.width == 3000)
    }

    @Test("a picture is never asked for beyond the pixels of the screenshot")
    func neverBeyondTheOriginal() async {
        let decoder = Decoder()
        let picture = picture(decoder: decoder)

        picture.fit(displaySize: CGSize(width: 1500, height: 1000), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes == [3000])
        picture.fit(displaySize: CGSize(width: 3000, height: 2000), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes == [3000])
    }

    @Test("a decode that fails keeps the picture, stops, and is tried again with the next resize")
    func failedDecode() async {
        let decoder = Decoder(succeeds: false)
        let picture = picture(decoder: decoder)

        picture.fit(displaySize: CGSize(width: 900, height: 600), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes == [2250])
        #expect(picture.image.width == 1200)
        #expect(picture.refinement == nil)

        picture.fit(displaySize: CGSize(width: 950, height: 633), backingScale: 2)
        await settle(picture)
        #expect(decoder.sizes.count == 2)
    }

    @Test("a decode with no more pixels than the picture has is not used, and starts no more")
    func neverSmallerAgain() async {
        // The picture has 1200 pixels across. One answer is smaller than that, the other the same.
        for answer in [600, 1200] {
            let decoder = Decoder(answer: answer)
            let picture = picture(decoder: decoder)

            picture.fit(displaySize: CGSize(width: 900, height: 600), backingScale: 2)
            await settle(picture)
            #expect(decoder.sizes == [2250], "an answer of \(answer) pixels")
            #expect(picture.image.width == 1200, "an answer of \(answer) pixels")
            #expect(picture.refinement == nil)
        }
    }

    @Test("the real decoder makes a picture of the size asked for from the PNG bytes")
    func realDecoder() throws {
        let source = Self.shot()
        let png = EncodedPNG(source)
        let decoded = try #require(PinPicture.decode(png, maxPixelSize: 1000))
        #expect(decoded.width == 1000)
        #expect(abs(decoded.height - 667) <= 1)
        let left = try color(of: decoded, x: 5, y: 5)
        let right = try color(of: decoded, x: 995, y: 5)
        #expect(left.red > 0.8 && left.blue < 0.2)
        #expect(right.blue > 0.8 && right.red < 0.2)
    }

    @Test("bytes that are no PNG make no picture, and no crash")
    func realDecoderOnGarbage() {
        #expect(PinPicture.decode(EncodedPNG { Data("not a png".utf8) }, maxPixelSize: 100) == nil)
        #expect(PinPicture.decode(EncodedPNG { nil }, maxPixelSize: 100) == nil)
    }

    // MARK: Clipboard

    @Test("the TIFF for the clipboard has every pixel and the size on screen of the screenshot")
    func tiffForTheClipboard() throws {
        let source = Self.shot(width: 600, height: 400, scale: 2)
        let png = EncodedPNG(source)
        let picture = PinPicture(
            shot: source, png: png, capturedAt: Date(),
            displaySize: CGSize(width: 150, height: 100),
            backingScale: 2)

        let data = try #require(picture.tiff())
        let bitmap = try #require(NSBitmapImageRep(data: data))
        #expect(bitmap.pixelsWide == 600)
        #expect(bitmap.pixelsHigh == 400)
        #expect(bitmap.size == CGSize(width: 300, height: 200))
    }
}
