import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import SnapFlare

/// How the picture of a custom background is read from its file (F-005, M10.3, third round): at
/// no more than 4096 pixels on the longer side, upright, in the color profile of the file, and
/// nothing for a file that is not a picture. Every file here is made in a folder of its own, from
/// synthetic pictures.
@Suite("CustomImageLoader")
struct CustomImageLoaderTests {
    /// Writes `image` as `type` to a file named `name` in `folder`, with the turn `orientation`
    /// when there is one: the numbers that EXIF has, 1 for as it is, 6 for a quarter turn.
    private static func write(
        _ image: CGImage, as type: UTType, named name: String, in folder: TemporaryFolder,
        orientation: Int? = nil
    ) throws -> URL {
        let url = folder.url.appendingPathComponent(name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    /// The color of a pixel in sRGB, which does not depend on how the pixels are stored.
    private func color(of image: CGImage, x: Int, y: Int) throws -> (red: CGFloat, blue: CGFloat) {
        let color = try #require(
            NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return (color.redComponent, color.blueComponent)
    }

    @Test("a picture is read at its own size when that is no more than 4096 pixels, in its colors")
    func smallPictureIsKept() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try Self.write(
            TestImages.redBlue(width: 640, height: 400), as: .png, named: "small.png", in: folder)

        let image = try #require(CustomImageLoader.decode(url))

        #expect(image.width == 640)
        #expect(image.height == 400)
        // Left red, right blue: not turned over, not shifted.
        let left = try color(of: image, x: 20, y: 200)
        let right = try color(of: image, x: 620, y: 200)
        #expect(left.red > 0.9 && left.blue < 0.1)
        #expect(right.red < 0.1 && right.blue > 0.9)
    }

    @Test("the longest side that is kept is 4096 pixels")
    func theCap() {
        #expect(CustomImageLoader.maxPixel == 4096)
    }

    @Test("a wide picture is read at 4096 pixels across, with its proportions")
    func widePictureIsReducedToTheCap() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try Self.write(
            TestImages.redBlue(width: 5000, height: 100), as: .png, named: "wide.png", in: folder)

        let image = try #require(CustomImageLoader.decode(url))

        #expect(image.width == 4096)
        // 100 × 4096 / 5000 = 81.9.
        #expect(abs(image.height - 82) <= 1)
    }

    @Test("a tall picture is read at 4096 pixels high, with its proportions")
    func tallPictureIsReducedToTheCap() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try Self.write(
            TestImages.redBlue(width: 100, height: 5000), as: .png, named: "tall.png", in: folder)

        let image = try #require(CustomImageLoader.decode(url))

        #expect(image.height == 4096)
        #expect(abs(image.width - 82) <= 1)
    }

    @Test("a picture of exactly 4096 pixels is not reduced")
    func pictureAtTheCapIsKept() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try Self.write(
            TestImages.redBlue(width: 4096, height: 64), as: .png, named: "exact.png", in: folder)

        let image = try #require(CustomImageLoader.decode(url))

        #expect(image.width == 4096)
        #expect(image.height == 64)
    }

    @Test("a photograph that is stored sideways is read upright, as the file says")
    func orientationIsApplied() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        // 40 × 20 stored, with the quarter turn that makes it 20 × 40 to look at.
        let url = try Self.write(
            TestImages.redBlue(width: 40, height: 20), as: .jpeg, named: "sideways.jpg",
            in: folder, orientation: 6)
        let plain = try Self.write(
            TestImages.redBlue(width: 40, height: 20), as: .jpeg, named: "plain.jpg", in: folder,
            orientation: 1)

        let turned = try #require(CustomImageLoader.decode(url))
        let upright = try #require(CustomImageLoader.decode(plain))

        #expect(turned.width == 20)
        #expect(turned.height == 40)
        #expect(upright.width == 40)
        #expect(upright.height == 20)
    }

    @Test("the color profile of the file is kept, in sRGB and in Display P3")
    func colorProfileIsKept() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        for displayP3 in [false, true] {
            let picture = TestImages.redBlue(width: 64, height: 40, displayP3: displayP3)
            let url = try Self.write(
                picture, as: .png, named: "profile-\(displayP3).png", in: folder)

            let image = try #require(CustomImageLoader.decode(url))

            #expect(image.colorSpace?.name == picture.colorSpace?.name, "P3: \(displayP3)")
        }
    }

    @Test("the formats that photographs and screenshots come in are read")
    func formats() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let picture = TestImages.redBlue(width: 32, height: 20)
        for (type, name) in [
            (UTType.png, "a.png"), (.jpeg, "a.jpg"), (.tiff, "a.tiff"), (.gif, "a.gif"),
            (.bmp, "a.bmp"),
        ] {
            let url = try Self.write(picture, as: type, named: name, in: folder)

            let image = try #require(CustomImageLoader.decode(url), "\(name)")

            #expect(image.width == 32 && image.height == 20, "\(name)")
        }
    }

    @Test("a file that is not a picture, an empty one, a folder and a missing one have no picture")
    func notAPicture() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let text = folder.url.appendingPathComponent("text.png")
        let empty = folder.url.appendingPathComponent("empty.jpg")
        let truncated = folder.url.appendingPathComponent("truncated.png")
        try Data("not an image".utf8).write(to: text)
        try Data().write(to: empty)
        let whole = try Self.write(
            TestImages.redBlue(width: 200, height: 120), as: .png, named: "whole.png", in: folder)
        try Data(contentsOf: whole).prefix(40).write(to: truncated)

        #expect(CustomImageLoader.decode(text) == nil)
        #expect(CustomImageLoader.decode(empty) == nil)
        #expect(CustomImageLoader.decode(truncated) == nil)
        #expect(CustomImageLoader.decode(folder.url) == nil)
        #expect(CustomImageLoader.decode(folder.url.appendingPathComponent("none.png")) == nil)
    }

    @MainActor
    @Test("the reader of the app gives the picture of a file, and nothing for a file that is not")
    func liveReader() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try Self.write(
            TestImages.redBlue(width: 300, height: 200), as: .png, named: "live.png", in: folder)
        let text = folder.url.appendingPathComponent("text.png")
        try Data("not an image".utf8).write(to: text)

        let image = await CustomImageLoader.live(url)
        let none = await CustomImageLoader.live(text)

        #expect(image?.width == 300)
        #expect(image?.height == 200)
        #expect(none == nil)
    }
}
