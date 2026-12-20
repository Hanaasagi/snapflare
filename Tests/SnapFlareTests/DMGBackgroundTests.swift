import CoreGraphics
import Foundation
import ImageIO
import Testing

/// The picture behind the icons of the installer disk image (F-016): `Resources/DMG/background@2x.png`,
/// drawn by `scripts/make-dmg-background.py` and committed. It is read here the way Finder reads
/// it, from the file in the repository, so that a picture that was swapped for another, or drawn
/// again with words in it, is noticed. How the window looks is for the owner's eyes (L4).
@Suite("DMGBackground")
struct DMGBackgroundTests {
    /// Pixels to a point in the picture: it is a 2x picture.
    private static let scale = 2

    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    private var file: URL {
        packageRoot().appendingPathComponent("Resources/DMG/background@2x.png")
    }

    /// The picture as rows of RGB, from the top left, or nil when it cannot be read.
    private struct Picture {
        let width: Int
        let height: Int
        private let bytes: [UInt8]

        init?(file: URL) {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                let context = CGContext(
                    data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let data = context.data else { return nil }
            width = image.width
            height = image.height
            bytes = Array(
                UnsafeBufferPointer(
                    start: data.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        }

        /// The color at a pixel, 0 to 255 for each of red, green and blue.
        func color(x: Int, y: Int) -> (red: Int, green: Int, blue: Int) {
            // The first row of the bitmap of a context is the top one.
            let index = (y * width + x) * 4
            return (Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2]))
        }

        func luminance(x: Int, y: Int) -> Double {
            let color = color(x: x, y: y)
            return
                (0.2126 * Double(color.red) + 0.7152 * Double(color.green)
                + 0.0722 * Double(color.blue)) / 255
        }
    }

    private func picture() throws -> Picture {
        try #require(Picture(file: file), "\(file.path) cannot be read as a picture")
    }

    /// The values of the `pHYs` chunk of a PNG: pixels to the meter, across and down.
    private func density(of file: URL) throws -> (across: UInt32, down: UInt32)? {
        let data = try Data(contentsOf: file)
        var offset = 8  // after the signature
        while offset + 12 <= data.count {
            let length = data[offset..<offset + 4].reduce(0) { ($0 << 8) | Int($1) }
            let type = String(decoding: data[offset + 4..<offset + 8], as: UTF8.self)
            if type == "pHYs", length >= 8 {
                let body = data[offset + 8..<offset + 16]
                let values = stride(from: 0, to: 8, by: 4).map { start in
                    body.dropFirst(start).prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
                }
                return (values[0], values[1])
            }
            offset += 12 + length
        }
        return nil
    }

    @Test("it is 1280 by 800 pixels, which Finder shows as 640 by 400 points")
    func size() throws {
        let picture = try picture()

        #expect(picture.width == 1280)
        #expect(picture.height == 800)
    }

    @Test("it says that it is a 2x picture: 5670 pixels to the meter, 144 to the inch")
    func density() throws {
        let found = try density(of: file)

        #expect(found?.across == 5670)
        #expect(found?.down == 5670)
    }

    @Test("the corners are the paper: white at the top, a light blue-gray at the bottom")
    func corners() throws {
        let picture = try picture()
        let right = picture.width - 1
        let bottom = picture.height - 1

        for (x, y) in [(0, 0), (right, 0)] {
            let color = picture.color(x: x, y: y)
            #expect((color.red, color.green, color.blue) == (255, 255, 255), "top (\(x), \(y))")
        }
        for (x, y) in [(0, bottom), (right, bottom)] {
            let color = picture.color(x: x, y: y)
            // #F0F2F5, give or take the rounding of the gradient.
            #expect(abs(color.red - 240) <= 1, "bottom (\(x), \(y)) red \(color.red)")
            #expect(abs(color.green - 242) <= 1, "bottom (\(x), \(y)) green \(color.green)")
            #expect(abs(color.blue - 245) <= 1, "bottom (\(x), \(y)) blue \(color.blue)")
        }
    }

    @Test("the arrow is there: dark ink between the two icons")
    func arrowIsThere() throws {
        let picture = try picture()
        let scale = Self.scale

        // The shaft runs from 255 to 374 points across, about 190 points down.
        var ink = 0
        for y in (150 * scale)..<(210 * scale) {
            for x in (255 * scale)..<(375 * scale) where picture.luminance(x: x, y: y) < 0.3 {
                ink += 1
            }
        }

        #expect(ink > 800, "\(ink) dark pixels")
    }

    @Test("the places of the icons are bare paper: Finder draws the icons, the picture does not")
    func iconPlacesAreBare() throws {
        let picture = try picture()
        let scale = Self.scale

        // An icon is 128 points, with its center at 170 and 470 points across, 190 down.
        var inked = 0
        for center in [170, 470] {
            for y in ((190 - 64) * scale)..<((190 + 64) * scale) {
                for x in ((center - 64) * scale)..<((center + 64) * scale)
                where picture.luminance(x: x, y: y) <= 0.9 {
                    inked += 1
                }
            }
        }

        #expect(inked == 0, "\(inked) dark pixels on the places of the icons")
    }

    @Test("the margins are bare paper: no mark in a corner, however faint, no frame")
    func marginsAreBare() throws {
        let picture = try picture()
        let scale = Self.scale

        // The paper has one color along a row, and so has all of the picture outside the box of
        // the arrow and its sparks. The marks that were in the corners of an earlier picture were
        // light gray, too light for `nothingToRead` to see.
        let box = (250 * scale)..<(380 * scale)
        let rows = (135 * scale)..<(210 * scale)
        var marked = 0
        var first = "none"
        for y in 0..<picture.height {
            let paper = picture.color(x: 0, y: y)
            for x in 0..<picture.width {
                if box.contains(x) && rows.contains(y) { continue }
                if picture.color(x: x, y: y) != paper {
                    if marked == 0 { first = "(\(x), \(y))" }
                    marked += 1
                }
            }
        }

        #expect(marked == 0, "\(marked) pixels are not paper, the first at \(first)")
    }

    @Test("there are no words: nothing is dark but the arrow and its sparks")
    func nothingToRead() throws {
        let picture = try picture()
        let scale = Self.scale

        // The arrow and the sparks fit in a box from 250 to 380 points across and 135 to 210 down.
        let box = (250 * scale)..<(380 * scale)
        let rows = (135 * scale)..<(210 * scale)
        var strays: [String] = []
        for y in 0..<picture.height {
            for x in 0..<picture.width {
                if box.contains(x) && rows.contains(y) { continue }
                if picture.luminance(x: x, y: y) < 0.6 { strays.append("(\(x), \(y))") }
            }
        }

        #expect(strays.isEmpty, "dark pixels outside the arrow: \(strays.prefix(5))")
    }
}
