import AppKit
import ImageIO
import Testing

@testable import SnapFlare

extension ClipboardWriter {
    /// Writes the way the capture flow does: the PNG is encoded once, here, and handed over.
    fileprivate func write(_ shot: Shot) throws {
        try write(shot, png: EncodedPNG(shot))
    }
}

/// Every test writes to a private, uniquely named pasteboard. The user's clipboard is never
/// touched.
@MainActor
@Suite("ClipboardWriter")
struct ClipboardWriterTests {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
    }

    /// Decodes image bytes the way another app would, through ImageIO.
    private func decode(_ data: Data?) throws -> CGImage {
        let data = try #require(data)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// The raw stored samples of one pixel, which do not depend on color management.
    private func samples(_ image: CGImage, x: Int, y: Int) -> [Int] {
        var pixel = [Int](repeating: 0, count: 5)
        NSBitmapImageRep(cgImage: image).getPixel(&pixel, atX: x, y: y)
        return Array(pixel.prefix(4))
    }

    /// The types the clipboard item itself offers. `NSPasteboard.types` also lists formats the
    /// system converts on demand, such as TIFF made from PNG, so it cannot show what was offered.
    private func offeredTypes(_ pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        pasteboard.pasteboardItems?.first?.types ?? []
    }

    @Test(
        "the pasted PNG keeps the pixels and the color profile",
        arguments: [(name: "sRGB", displayP3: false), (name: "Display P3", displayP3: true)])
    func pngKeepsPixelsAndProfile(name: String, displayP3: Bool) throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let source = TestImages.redBlue(width: 40, height: 20, displayP3: displayP3)

        try ClipboardWriter(pasteboard: pasteboard).write(Shot(image: source, scale: 2))

        let pasted = try decode(pasteboard.data(forType: .png))
        #expect(pasted.width == 40)
        #expect(pasted.height == 20)
        #expect(pasted.colorSpace?.name == source.colorSpace?.name)
        let left = samples(pasted, x: 5, y: 5)
        let right = samples(pasted, x: 35, y: 5)
        #expect(left == samples(source, x: 5, y: 5))
        #expect(right == samples(source, x: 35, y: 5))
        #expect(left != right)
    }

    @Test("the pasted image records its size on screen, so apps do not paste it twice as large")
    func recordsTheSizeOnScreen() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        // 40 x 20 pixels from a 2x display is 20 x 10 points, which is 144 pixels per inch.
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 2)

        try ClipboardWriter(pasteboard: pasteboard).write(shot)

        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            let data = try #require(pasteboard.data(forType: type))
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let properties = try #require(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyDPIWidth] as? Double == 144, "\(type.rawValue)")
            #expect(properties[kCGImagePropertyDPIHeight] as? Double == 144, "\(type.rawValue)")
        }
    }

    @Test("writing does not wait for the image to be encoded")
    func writeDoesNotWaitForEncoding() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        // Random pixels do not compress, so encoding this 4K image takes several hundred
        // milliseconds. A write that waited for the encoder could not be fast.
        let shot = Shot(image: TestImages.noise(width: 3840, height: 2160), scale: 2)
        let writer = ClipboardWriter(pasteboard: pasteboard)

        let elapsed = try ContinuousClock().measure { try writer.write(shot) }

        // The write itself takes a few milliseconds; this leaves room for a busy machine.
        #expect(elapsed < .milliseconds(100))
        // The promise is kept all the same: reading waits for the background encoding.
        let pasted = try decode(pasteboard.data(forType: .png))
        #expect(pasted.width == 3840)
        #expect(pasted.height == 2160)
    }

    @Test("the pasteboard serves the PNG it was handed instead of encoding one of its own")
    func servesTheSharedPNG() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 2)
        // Not an image at all: a pasteboard that encoded the shot itself would never produce it.
        let handedOver = Data("bytes that no encoder would produce".utf8)

        try ClipboardWriter(pasteboard: pasteboard).write(shot, png: EncodedPNG { handedOver })

        #expect(pasteboard.data(forType: .png) == handedOver)
    }

    @Test("a small screenshot also offers TIFF, with the same pixel size")
    func smallImageOffersTIFF() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 2)

        try ClipboardWriter(pasteboard: pasteboard).write(shot)

        #expect(offeredTypes(pasteboard) == [.png, .tiff])
        let tiff = try decode(pasteboard.data(forType: .tiff))
        #expect(tiff.width == 40)
        #expect(tiff.height == 20)
    }

    @Test("TIFF is offered only below the pixel limit")
    func tiffStopsAtTheLimit() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let writer = ClipboardWriter(pasteboard: pasteboard, tiffPixelLimit: 100)

        // 99 pixels is below the limit.
        try writer.write(Shot(image: TestImages.redBlue(width: 9, height: 11), scale: 1))
        #expect(offeredTypes(pasteboard) == [.png, .tiff])

        // Exactly 100 pixels is not "fewer than" the limit.
        try writer.write(Shot(image: TestImages.redBlue(width: 10, height: 10), scale: 1))
        #expect(offeredTypes(pasteboard) == [.png])
    }

    @Test("an image known only as PNG bytes is written with a TIFF made on demand")
    func writesPNGBytesWithoutAShot() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let png = Data("the PNG bytes".utf8)
        let tiff = Data("the TIFF bytes".utf8)

        try ClipboardWriter(pasteboard: pasteboard).write(
            png: EncodedPNG { png }, pixelCount: 50, tiff: { tiff })

        #expect(offeredTypes(pasteboard) == [.png, .tiff])
        #expect(pasteboard.data(forType: .png) == png)
        #expect(pasteboard.data(forType: .tiff) == tiff)
    }

    @Test("the TIFF of PNG bytes is made only below the pixel limit")
    func tiffOfPNGBytesStopsAtTheLimit() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let writer = ClipboardWriter(pasteboard: pasteboard, tiffPixelLimit: 100)
        let made = CallLog<Int>()

        try writer.write(png: EncodedPNG { Data("a".utf8) }, pixelCount: 99) {
            made.append(99)
            return Data("tiff".utf8)
        }
        #expect(offeredTypes(pasteboard) == [.png, .tiff])
        #expect(pasteboard.data(forType: .tiff) == Data("tiff".utf8))

        try writer.write(png: EncodedPNG { Data("b".utf8) }, pixelCount: 100) {
            made.append(100)
            return Data("tiff".utf8)
        }
        #expect(offeredTypes(pasteboard) == [.png])
        #expect(pasteboard.data(forType: .png) == Data("b".utf8))
        // The closure of the second write was never called.
        #expect(made.values == [99])
    }

    @Test("the previous clipboard contents are replaced")
    func replacesPreviousContents() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("old text", forType: .string)

        try ClipboardWriter(pasteboard: pasteboard).write(
            Shot(image: TestImages.redBlue(width: 4, height: 4), scale: 1))

        #expect(pasteboard.string(forType: .string) == nil)
        #expect(offeredTypes(pasteboard).contains(.png))
    }

    @Test("a second screenshot replaces the first")
    func latestScreenshotWins() throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let writer = ClipboardWriter(pasteboard: pasteboard)

        try writer.write(Shot(image: TestImages.redBlue(width: 8, height: 8), scale: 1))
        try writer.write(Shot(image: TestImages.redBlue(width: 16, height: 6), scale: 1))

        let pasted = try decode(pasteboard.data(forType: .png))
        #expect(pasted.width == 16)
        #expect(pasted.height == 6)
    }
}
