import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

/// The ring that is the cursor of the pen and the mosaic (F-005): how wide it is and what it looks
/// like. What the system does with the cursor on the screen is for L4.
@MainActor
@Suite("BrushCursor")
struct BrushCursorTests {
    // MARK: The size

    @Test("the ring is as wide on the screen as the line is, rounded, from 8 points to 120")
    func diameters() {
        // The medium brush of a mosaic is 28 points wide.
        #expect(BrushCursor.diameter(width: 28, scale: 1) == 28)
        #expect(BrushCursor.diameter(width: 28, scale: 0.5) == 14)
        #expect(BrushCursor.diameter(width: 28, scale: 2) == 56)
        #expect(BrushCursor.diameter(width: 28, scale: 0.85) == 24)

        // A line of 2 points at 50% would be a speck: 8 points is the least. The pen is 2, 4 or
        // 8 points wide, so at 100% all of them have the same ring, and at 200% not.
        #expect(BrushCursor.diameter(width: 2, scale: 0.5) == 8)
        #expect(BrushCursor.diameter(width: 4, scale: 1) == 8)
        #expect(BrushCursor.diameter(width: 8, scale: 1) == 8)
        #expect(BrushCursor.diameter(width: 8, scale: 2) == 16)

        // The widest brush at the most the editor zooms is more than a cursor can be.
        #expect(BrushCursor.diameter(width: 48, scale: 16) == 120)
        #expect(BrushCursor.diameter(width: 48, scale: 2) == 96)
    }

    @Test("a width or a scale that is not finite is the least ring, not a crash")
    func notFinite() {
        #expect(BrushCursor.diameter(width: .nan, scale: 1) == 8)
        #expect(BrushCursor.diameter(width: 28, scale: .infinity) == 8)
    }

    @Test("the footprint of a band is as tall as the band on the screen, from 8 points to 120")
    func bandHeights() {
        #expect(BrushCursor.bandHeight(width: 20, scale: 1) == 20)
        #expect(BrushCursor.bandHeight(width: 20, scale: 0.5) == 10)
        #expect(BrushCursor.bandHeight(width: 8, scale: 0.5) == 8)
        #expect(BrushCursor.bandHeight(width: 64, scale: 4) == 120)
        #expect(BrushCursor.bandHeight(width: .nan, scale: 1) == 8)
        #expect(BrushCursor.bandHeight(width: 20, scale: .infinity) == 8)
    }

    // MARK: The picture

    /// The pixels of `image` as red, green, blue and alpha (not premultiplied away: alpha is kept
    /// as it is), a row after the other from the top, and the width in pixels.
    private func pixels(of image: CGImage) throws -> (bytes: [UInt8], width: Int) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        try #require(drawn)
        return (bytes, image.width)
    }

    /// The pixel that has the point (`x`, `y`) of the cursor in it, in points from the top left:
    /// the image has two pixels to the point.
    private func pixel(_ picture: (bytes: [UInt8], width: Int), _ x: CGFloat, _ y: CGFloat) -> (
        red: Int, alpha: Int
    ) {
        let index = (Int(y * 2) * picture.width + Int(x * 2)) * 4
        return (Int(picture.bytes[index]), Int(picture.bytes[index + 3]))
    }

    @Test("the image has room for the ring and its halo, at two pixels to the point")
    func imageSize() throws {
        let image = try #require(BrushCursor.image(diameter: 40))
        #expect(BrushCursor.side(forDiameter: 40) == 46)
        #expect(image.width == 92 && image.height == 92)
    }

    @Test("a ring of 40: dark on a light halo, and nothing else, not even in the middle")
    func ring() throws {
        let image = try #require(BrushCursor.image(diameter: 40))
        let picture = try pixels(of: image)
        // The middle of the image is (23, 23) points and the ring is 20 points from it.
        let middle: CGFloat = 23

        // The ring, to the right of the middle and above it: dark.
        let right = pixel(picture, middle + 20.25, middle)
        #expect(right.alpha > 200 && right.red < 80)
        let above = pixel(picture, middle, middle - 20.25)
        #expect(above.alpha > 200 && above.red < 80)
        // Just outside the dark line is the light halo.
        let halo = pixel(picture, middle + 21.25, middle)
        #expect(halo.alpha > 150 && halo.red > 200)
        // Inside the ring, the middle too, and outside the halo: nothing, so what is under the
        // cursor can be seen.
        #expect(pixel(picture, middle, middle).alpha == 0)
        #expect(pixel(picture, middle + 10, middle).alpha == 0)
        #expect(pixel(picture, middle + 10, middle + 10).alpha == 0)
        #expect(pixel(picture, 0.25, 0.25).alpha == 0)
        #expect(pixel(picture, 45.5, 45.5).alpha == 0)
    }

    @Test("no ring has a dot in the middle, large or small: the ring alone shows where it is")
    func noDot() throws {
        // The sizes the pen and the mosaic have, from the least to the most, and the one at which
        // a dot used to be added.
        for diameter in [8, 13, 14, 16, 28, 56, 120] {
            let picture = try pixels(of: try #require(BrushCursor.image(diameter: diameter)))
            let middle = CGFloat(BrushCursor.side(forDiameter: diameter)) / 2
            // The middle and the points round it, where a dot of 2 points would have been. The
            // halo of the smallest ring starts 2.5 points from its middle; a pixel is half a
            // point wide, so the pixels of these points are all inside it.
            let offsets: [(CGFloat, CGFloat)] = [
                (0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1),
            ]
            for (dx, dy) in offsets {
                #expect(
                    pixel(picture, middle + dx, middle + dy).alpha == 0,
                    "a ring of \(diameter) has ink at (\(dx), \(dy)) from its middle")
            }
        }
    }

    @Test("the footprint of a band is a hollow rectangle with room for its halo")
    func bandPicture() throws {
        let height = 20
        let side = BrushCursor.bandSide(height: height)
        #expect(side.height == CGFloat(height + 2 * BrushCursor.margin))
        #expect(side.width == HighlightBand.tipLength + 2 * CGFloat(BrushCursor.margin))
        let image = try #require(BrushCursor.bandImage(height: height))
        #expect(image.width == Int(side.width * 2) && image.height == Int(side.height * 2))

        let picture = try pixels(of: image)
        let middleX = side.width / 2
        let middleY = side.height / 2
        // The long edge, to the left of the middle: dark on a light halo.
        let edge = pixel(picture, middleX - HighlightBand.tipLength / 2, middleY)
        #expect(edge.alpha > 200 && edge.red < 80)
        let halo = pixel(picture, middleX - HighlightBand.tipLength / 2 - 1.25, middleY)
        #expect(halo.alpha > 150 && halo.red > 200)
        // The short edge, above the middle: the same line.
        let top = pixel(picture, middleX, middleY - CGFloat(height) / 2)
        #expect(top.alpha > 200 && top.red < 80)
        // Inside, the middle too, and outside the halo: nothing.
        #expect(pixel(picture, middleX, middleY).alpha == 0)
        #expect(pixel(picture, 0.25, 0.25).alpha == 0)
    }

    // MARK: The cursor

    @Test("the band cursor has its hot spot in the middle, and each height is made once")
    func bandCursor() {
        let cursor = BrushCursor.bandCursor(height: 20)
        let side = BrushCursor.bandSide(height: 20)
        let hotSpot = cursor.hotSpot == NSPoint(x: side.width / 2, y: side.height / 2)
        #expect(hotSpot)
        #expect(BrushCursor.bandCursor(height: 20) === cursor)
        #expect(BrushCursor.bandCursor(height: 32) !== cursor)
    }

    @Test("the cursor has its hot spot in the middle of the ring, and each size is made once")
    func cursor() {
        let cursor = BrushCursor.cursor(diameter: 40)
        let side = CGFloat(BrushCursor.side(forDiameter: 40))
        // Compared first and reported as flags: describing an `NSCursor` in a failure message
        // takes the test process down in a process with no window server.
        let hotSpot = cursor.hotSpot == NSPoint(x: side / 2, y: side / 2)
        let size = cursor.image.size == NSSize(width: side, height: side)
        let again = BrushCursor.cursor(diameter: 40) === cursor
        let other = BrushCursor.cursor(diameter: 41) !== cursor
        #expect(hotSpot)
        #expect(size)
        #expect(again)
        #expect(other)
    }
}
