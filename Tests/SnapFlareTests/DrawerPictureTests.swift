import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The picture of a tile of the drawer, and what a drag out of the tile carries along with the
/// pointer, looked at in pixels. The drag image is the picture and nothing else: no buttons, no
/// ring, no check and no time.
@MainActor
@Suite("DrawerPicture")
struct DrawerPictureTests {
    /// A picture whose middle half is red and whose ends are blue, banded across its longer side,
    /// so what a crop keeps is easy to tell.
    private func banded(width: Int, height: Int) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(
            width >= height
                ? CGRect(x: width / 4, y: 0, width: width / 2, height: height)
                : CGRect(x: 0, y: height / 4, width: width, height: height / 2))
        return context.makeImage()!
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red > 180 && pixel.green < 90 && pixel.blue < 90
    }

    /// The pixels of the drag image, as many as it has.
    private func pixels(of image: NSImage?) throws -> RenderedImage {
        let image = try #require(image)
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        return RenderedImage(cgImage)
    }

    // MARK: Size

    @Test(
        "the drag image is the picture of the tile at its size, in as many pixels as the screen has",
        arguments: [1.0, 2.0])
    func size(scale: Double) throws {
        let image = DrawerPicture.dragImage(of: banded(width: 400, height: 100), scale: scale)

        #expect(image?.size == CGSize(width: 176, height: 112))
        let pixels = try pixels(of: image)
        #expect(pixels.width == Int(176 * scale))
        #expect(pixels.height == Int(112 * scale))
    }

    // MARK: Picture

    @Test("a wide picture fills the image from its center, so the ends are cut off")
    func widePictureIsCropped() throws {
        let image = try pixels(
            of: DrawerPicture.dragImage(of: banded(width: 400, height: 100), scale: 1))

        #expect(isRed(image.pixel(column: 4, row: 56)))
        #expect(isRed(image.pixel(column: 171, row: 56)))
        #expect(isRed(image.pixel(column: 88, row: 4)))
        #expect(isRed(image.pixel(column: 88, row: 107)))
    }

    @Test("a tall picture fills the image from its center, so the top and bottom are cut off")
    func tallPictureIsCropped() throws {
        let image = try pixels(
            of: DrawerPicture.dragImage(of: banded(width: 100, height: 400), scale: 1))

        #expect(isRed(image.pixel(column: 4, row: 56)))
        #expect(isRed(image.pixel(column: 171, row: 56)))
        #expect(isRed(image.pixel(column: 88, row: 4)))
        #expect(isRed(image.pixel(column: 88, row: 107)))
    }

    @Test("the corners are rounded: outside them nothing is drawn, and along the edges it is")
    func roundedCorners() throws {
        let image = try pixels(
            of: DrawerPicture.dragImage(of: PreviewShots.plain(1).image, scale: 1))

        #expect(image.pixel(column: 0, row: 0).isEmpty)
        #expect(image.pixel(column: 175, row: 0).isEmpty)
        #expect(image.pixel(column: 0, row: 111).isEmpty)
        #expect(image.pixel(column: 175, row: 111).isEmpty)
        #expect(!image.pixel(column: 0, row: 56).isEmpty)
        #expect(!image.pixel(column: 88, row: 0).isEmpty)
    }

    @Test("the picture has a one pixel outline, so a white screenshot has an edge")
    func outline() throws {
        let image = try pixels(
            of: DrawerPicture.dragImage(of: PreviewShots.plain(1).image, scale: 1))

        #expect(!image.pixel(column: 0, row: 56).isWhite)
        #expect(image.pixel(column: 0, row: 56).alpha == 255)
        #expect(image.pixel(column: 3, row: 56).isWhite)
    }

    @Test("a picture that is not decoded yet is the empty box, and not nothing")
    func pictureNotDecodedYet() throws {
        let image = try pixels(of: DrawerPicture.dragImage(of: nil, scale: 1))

        #expect(image.pixel(column: 88, row: 56).alpha == 255)
        #expect(image.pixel(column: 0, row: 0).isEmpty)
    }

    @Test("the picture on the drawer is the same view, at one pixel per point")
    func viewIsTheImage() throws {
        let picture = banded(width: 400, height: 100)
        let view = try #require(RenderedImage(DrawerPicture(picture: picture)))
        let image = try pixels(of: DrawerPicture.dragImage(of: picture, scale: 1))

        #expect(view.width == image.width)
        #expect(view.height == image.height)
        #expect(
            view.differences(
                from: image, in: CGRect(x: 0, y: 0, width: view.width, height: view.height)) == 0)
    }
}
