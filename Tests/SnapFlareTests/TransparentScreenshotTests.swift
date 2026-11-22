import AppKit
import ImageIO
import SwiftUI
import Testing

@testable import SnapFlare

/// A window screenshot has transparent pixels where the window has rounded corners or is not
/// opaque (F-002). These tests follow one such image through every place it goes, with the real
/// encoders and writers, and look at the pixels that come out the other end.
@MainActor
@Suite("Transparent screenshots")
struct TransparentScreenshotTests {
    /// 400 x 300 pixels on a 2x display: the left fifth is transparent, the rest is opaque blue.
    private func windowLikeShot() -> Shot {
        let context = CGContext(
            data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: 80, y: 0, width: 320, height: 300))
        return Shot(image: context.makeImage()!, scale: 2)
    }

    /// Decodes image bytes the way another app would, through ImageIO.
    private func decode(_ data: Data?) throws -> CGImage {
        let data = try #require(data)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// The transparent band is still transparent, and the rest is still opaque and blue.
    private func expectTransparentBand(
        in image: CGImage, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let pixels = RenderedImage(image)
        let band = pixels.pixel(column: image.width / 20, row: image.height / 2)
        let rest = pixels.pixel(column: image.width * 3 / 5, row: image.height / 2)
        #expect(band.alpha == 0, "the band is transparent", sourceLocation: sourceLocation)
        #expect(rest.alpha == 255, "the rest is opaque", sourceLocation: sourceLocation)
        #expect(rest.blue > 200, "the rest is blue", sourceLocation: sourceLocation)
        #expect(rest.red < 50, "the rest is blue", sourceLocation: sourceLocation)
    }

    @Test("the PNG keeps the transparent pixels")
    func pngKeepsTransparency() throws {
        let png = try EncodedPNG(windowLikeShot()).data()

        let image = try decode(png)

        #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipFirst)
        expectTransparentBand(in: image)
    }

    @Test("the clipboard offers the transparent pixels both as PNG and as TIFF")
    func clipboardKeepsTransparency() throws {
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let shot = windowLikeShot()

        try ClipboardWriter(pasteboard: pasteboard).write(shot, png: EncodedPNG(shot))

        expectTransparentBand(in: try decode(pasteboard.data(forType: .png)))
        expectTransparentBand(in: try decode(pasteboard.data(forType: .tiff)))
    }

    @Test("the thumbnail draws the transparent pixels as transparent")
    func thumbnailKeepsTransparency() throws {
        let picture = try #require(RenderedImage(ThumbnailPicture(shot: windowLikeShot())))

        let band = picture.pixel(column: picture.width / 20, row: picture.height / 2)
        let rest = picture.pixel(column: picture.width * 3 / 5, row: picture.height / 2)

        #expect(band.alpha == 0)
        #expect(rest.alpha == 255)
        #expect(rest.blue > 200)
    }

    @Test("the small image of a recent screenshot keeps the transparent pixels")
    func recentThumbnailKeepsTransparency() throws {
        let shot = windowLikeShot()

        let small = try #require(RecentThumbnail.make(from: shot.image))
        let stored = try #require(RecentThumbnail.encode(small))
        let read = try #require(RecentThumbnail.decode(stored))

        expectTransparentBand(in: read)
    }

    @Test("the screenshot file keeps the transparent pixels")
    func fileKeepsTransparency() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let png = try EncodedPNG(windowLikeShot()).data()

        let file = try ScreenshotFileWriter.write(png, named: "window", in: folder.url)

        expectTransparentBand(in: try decode(Data(contentsOf: file)))
    }
}
