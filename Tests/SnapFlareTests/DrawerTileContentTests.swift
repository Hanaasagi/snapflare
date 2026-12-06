import SwiftUI
import Testing

@testable import SnapFlare

/// What a tile of the drawer draws, looked at in pixels. Where the pointer is, which keys are
/// pressed and what a click does belong to `DrawerStripView`; here the tile is only given what to
/// show.
@MainActor
@Suite("DrawerTileContent")
struct DrawerTileContentTests {
    private let now = Date()

    /// The picture box in the slot, in AppKit's geometry: the origin at the bottom left. The cell
    /// starts `rowInset` in from the slot, and the picture is above the caption.
    private var pictureBox: CGRect {
        DrawerGeometry.pictureFrame.offsetBy(
            dx: DrawerGeometry.rowInset, dy: DrawerGeometry.rowInset)
    }
    private var captionBox: CGRect {
        DrawerGeometry.captionFrame.offsetBy(
            dx: DrawerGeometry.rowInset, dy: DrawerGeometry.rowInset)
    }

    private func render(
        picture: CGImage? = PreviewShots.plain(1).image, damaged: Bool = false,
        selected: Bool = false, buttons: DrawerGeometry.Buttons = .none, checked: Bool = false
    ) -> RenderedImage {
        RenderedImage(
            DrawerTileContent(
                record: PreviewDrawer.record(secondsAgo: 120, damaged: damaged), picture: picture,
                isSelected: selected, buttons: buttons, isChecked: checked, now: now))!
    }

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

    // MARK: Size

    @Test("a tile fills its slot: the cell, with the room the selection ring needs around it")
    func slot() {
        let image = render()

        #expect(DrawerTileContent.slotSize == CGSize(width: 188, height: 149))
        #expect(image.width == 188)
        #expect(image.height == 149)
    }

    // MARK: Picture

    @Test("a wide picture fills the box from its center, so the ends are cut off")
    func widePictureIsCropped() {
        let image = render(picture: banded(width: 400, height: 100))
        let box = pictureBox

        #expect(isRed(image.pixel(at: CGPoint(x: box.minX + 4, y: box.midY))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.maxX - 4, y: box.midY))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.midX, y: box.maxY - 4))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.midX, y: box.minY + 4))))
    }

    @Test("a tall picture fills the box from its center, so the top and bottom are cut off")
    func tallPictureIsCropped() {
        let image = render(picture: banded(width: 100, height: 400))
        let box = pictureBox

        #expect(isRed(image.pixel(at: CGPoint(x: box.minX + 4, y: box.midY))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.maxX - 4, y: box.midY))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.midX, y: box.maxY - 4))))
        #expect(isRed(image.pixel(at: CGPoint(x: box.midX, y: box.minY + 4))))
    }

    @Test("a picture that is not decoded yet leaves the box empty, and nothing is drawn on it")
    func pictureNotDecodedYet() {
        let image = render(picture: nil)

        #expect(image.pixel(at: CGPoint(x: pictureBox.midX, y: pictureBox.midY)).isWhite)
        #expect(image.pixel(at: CGPoint(x: pictureBox.minX + 8, y: pictureBox.minY + 8)).isWhite)
    }

    @Test("the picture has a one pixel outline, so a white screenshot has an edge")
    func outline() {
        let image = render()
        let edge = image.pixel(at: CGPoint(x: pictureBox.minX + 0.5, y: pictureBox.midY))
        let inside = image.pixel(at: CGPoint(x: pictureBox.minX + 3, y: pictureBox.midY))

        #expect(!edge.isWhite)
        #expect(edge.alpha == 255)
        #expect(inside.isWhite)
    }

    @Test("a damaged record draws a placeholder and never its picture")
    func damaged() {
        let pending = render(picture: nil)
        let red = render(picture: banded(width: 400, height: 100), damaged: true)

        #expect(red.differences(from: pending, in: pictureBox) > 200)
        #expect(!isRed(red.pixel(at: CGPoint(x: pictureBox.minX + 4, y: pictureBox.midY))))
    }

    // MARK: Selection

    @Test("the selection ring is drawn outside the picture, and only on the selected tile")
    func ring() {
        let plain = render()
        let selected = render(selected: true)
        let above = CGRect(x: 40, y: pictureBox.maxY + 2, width: 100, height: 3)
        let left = CGRect(x: pictureBox.minX - 5, y: 60, width: 3, height: 40)

        #expect(selected.differences(from: plain, in: above) > 250)
        #expect(selected.differences(from: plain, in: left) > 100)
        // The picture itself is untouched, and so is the gap between it and the ring.
        #expect(selected.differences(from: plain, in: pictureBox.insetBy(dx: 2, dy: 2)) == 0)
        #expect(
            selected.differences(
                from: plain, in: CGRect(x: 40, y: pictureBox.maxY, width: 100, height: 2)) == 0)
    }

    @Test("the time under the selected tile is on a pill, and under the others it is plain")
    func pill() {
        let plain = render()
        let selected = render(selected: true)
        let strip = CGRect(
            x: captionBox.minX, y: captionBox.minY, width: captionBox.width,
            height: captionBox.height)

        #expect(selected.differences(from: plain, in: strip) > 150)
        // The pill is as wide as its text, so it leaves the ends of the caption alone.
        #expect(
            selected.differences(
                from: plain,
                in: CGRect(
                    x: captionBox.minX, y: captionBox.minY, width: 20, height: captionBox.height))
                == 0)
        #expect(
            selected.differences(
                from: plain,
                in: CGRect(
                    x: captionBox.maxX - 20, y: captionBox.minY, width: 20,
                    height: captionBox.height)) == 0)
    }

    // MARK: Buttons

    private func isButton(_ image: RenderedImage, _ frame: CGRect) -> Bool {
        let moved = frame.offsetBy(dx: DrawerGeometry.rowInset, dy: DrawerGeometry.rowInset)
        return image.pixel(at: CGPoint(x: moved.minX + 2, y: moved.midY)).isDark
            && image.pixel(at: CGPoint(x: moved.maxX - 2, y: moved.midY)).isDark
    }

    @Test("Copy, Pin and Delete are drawn where the clicks are taken, in the top right corner")
    func allButtons() {
        let image = render(buttons: .copyPinAndDelete)

        #expect(isButton(image, DrawerGeometry.copyButtonFrame))
        #expect(isButton(image, DrawerGeometry.pinButtonFrame))
        #expect(isButton(image, DrawerGeometry.deleteButtonFrame))
    }

    @Test("a damaged tile has only the Delete button")
    func deleteOnly() {
        let image = render(buttons: .deleteOnly)

        #expect(!isButton(image, DrawerGeometry.copyButtonFrame))
        #expect(!isButton(image, DrawerGeometry.pinButtonFrame))
        #expect(isButton(image, DrawerGeometry.deleteButtonFrame))
    }

    @Test("a tile the pointer does not have shows no buttons")
    func noButtons() {
        let image = render(buttons: .none)

        #expect(!isButton(image, DrawerGeometry.copyButtonFrame))
        #expect(!isButton(image, DrawerGeometry.pinButtonFrame))
        #expect(!isButton(image, DrawerGeometry.deleteButtonFrame))
    }

    @Test("the pin button has a symbol of its own: it is not the copy button drawn again")
    func pinLooksDifferent() {
        let image = render(buttons: .copyPinAndDelete)
        func corner(_ frame: CGRect) -> CGPoint {
            CGPoint(
                x: frame.minX + DrawerGeometry.rowInset, y: frame.minY + DrawerGeometry.rowInset)
        }
        let copy = corner(DrawerGeometry.copyButtonFrame)
        let pin = corner(DrawerGeometry.pinButtonFrame)

        // The symbols are white on dark, so the red component tells where they are.
        var different = 0
        for across in 0..<Int(DrawerGeometry.buttonSize) {
            for up in 0..<Int(DrawerGeometry.buttonSize) {
                let first = image.pixel(
                    at: CGPoint(x: copy.x + CGFloat(across), y: copy.y + CGFloat(up)))
                let second = image.pixel(
                    at: CGPoint(x: pin.x + CGFloat(across), y: pin.y + CGFloat(up)))
                if abs(Int(first.red) - Int(second.red)) > 40 { different += 1 }
            }
        }
        #expect(different > 30)
    }

    @Test("the picture of a tile is the picture that a drag carries away")
    func sameAsTheDragPicture() throws {
        let picture = banded(width: 400, height: 100)
        let tile = render(picture: picture)
        let alone = try #require(RenderedImage(DrawerPicture(picture: picture)))
        let inset = Int(DrawerGeometry.rowInset)

        #expect(alone.width == Int(DrawerGeometry.tileWidth))
        for (column, row) in [(0, 0), (0, 56), (4, 56), (88, 4), (88, 56), (171, 56), (88, 107)] {
            let inTile = tile.pixel(column: inset + column, row: inset + row)
            let onItsOwn = alone.pixel(column: column, row: row)
            #expect(abs(Int(inTile.red) - Int(onItsOwn.red)) < 4, "\(column), \(row)")
            #expect(abs(Int(inTile.green) - Int(onItsOwn.green)) < 4, "\(column), \(row)")
            #expect(abs(Int(inTile.blue) - Int(onItsOwn.blue)) < 4, "\(column), \(row)")
            #expect(abs(Int(inTile.alpha) - Int(onItsOwn.alpha)) < 4, "\(column), \(row)")
        }
    }

    // MARK: Copied

    @Test("a tile that was copied is dimmed over its picture, and nothing around it changes")
    func checked() {
        let plain = render()
        let copied = render(checked: true)

        #expect(copied.differences(from: plain, in: pictureBox.insetBy(dx: 8, dy: 8)) > 10_000)
        #expect(copied.differences(from: plain, in: captionBox) == 0)
        // The corners of the picture are rounded, and the dimming follows them.
        #expect(
            copied.pixel(at: CGPoint(x: pictureBox.minX + 0.5, y: pictureBox.maxY - 0.5)).isEmpty)
    }
}
