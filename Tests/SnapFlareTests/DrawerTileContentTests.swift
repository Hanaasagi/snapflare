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
        selected: Bool = false, buttons: DrawerGeometry.Buttons = .none, checked: Bool = false,
        scheme: ColorScheme = .light, behind: Color = .clear
    ) -> RenderedImage {
        RenderedImage(
            DrawerTileContent(
                record: PreviewDrawer.record(secondsAgo: 120, damaged: damaged), picture: picture,
                isSelected: selected, buttons: buttons, isChecked: checked, now: now
            )
            .background(behind),
            colorScheme: scheme)!
    }

    /// The row of pixels through the middle of the caption, counted from the top.
    private func captionRow(of image: RenderedImage) -> Int {
        image.height - Int(captionBox.midY)
    }

    /// The columns the capsule takes in the middle of the caption: everything that is drawn there
    /// is on it, so one run of pixels that are not empty.
    private func capsule(of image: RenderedImage) -> Range<Int>? {
        let runs = image.runs(inRow: captionRow(of: image)) { !$0.isEmpty }
        return runs.count == 1 ? runs[0] : nil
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

    @Test("the time of every tile is on a capsule of the same size, selected or not")
    func capsuleOfEveryTile() throws {
        let plain = render()
        let selected = render(selected: true)
        let quiet = try #require(capsule(of: plain))
        let accent = try #require(capsule(of: selected))

        // The faint edge pixels of the quiet capsule round to nothing, so the two agree to within
        // a pixel at either end; a capsule that grew with the selection would be far off.
        #expect(abs(quiet.lowerBound - accent.lowerBound) <= 1)
        #expect(abs(quiet.upperBound - accent.upperBound) <= 1)
        // The capsule is as wide as its text, so it leaves the ends of the caption alone.
        #expect(quiet.lowerBound > Int(captionBox.minX) + 20)
        #expect(quiet.upperBound < Int(captionBox.maxX) - 20)
        #expect(quiet.count > 30)
        // And it is as high as the caption, to its top row and its bottom one, and no higher.
        let column = (quiet.lowerBound + quiet.upperBound) / 2
        let topRow = plain.height - Int(captionBox.maxY)
        let bottomRow = plain.height - Int(captionBox.minY) - 1
        #expect(!plain.pixel(column: column, row: topRow).isEmpty)
        #expect(!plain.pixel(column: column, row: bottomRow).isEmpty)
        #expect(plain.pixel(column: column, row: topRow - 2).isEmpty)
        #expect(plain.pixel(column: column, row: bottomRow + 3).isEmpty)
    }

    /// What the caption says in the render, which is made in English.
    private var captionText: String {
        DrawerText.caption(
            of: PreviewDrawer.record(secondsAgo: 120, damaged: false), now: now,
            locale: Locale(identifier: "en_US"))
    }

    @Test("the capsule is as wide as its text and a margin of eight points on either side")
    func capsuleWidth() throws {
        let image = render(selected: true)
        let accent = try #require(capsule(of: image))
        let font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let text = Int(
            (captionText as NSString).size(withAttributes: [.font: font]).width.rounded(.up))

        // The edge of the capsule is anti-aliased, which takes a pixel or two more on each side.
        #expect((text + 16)...(text + 19) ~= accent.count)
    }

    /// The pixels of the caption that are on the capsule, which is to say where the text is
    /// drawn, as the rows of the caption and the columns of the capsule.
    private func capsulePixels(of image: RenderedImage) throws -> [RenderedImage.Pixel] {
        let run = try #require(capsule(of: image))
        var pixels: [RenderedImage.Pixel] = []
        for row in (image.height - Int(captionBox.maxY))..<(image.height - Int(captionBox.minY)) {
            for column in run {
                pixels.append(image.pixel(column: column, row: row))
            }
        }
        return pixels
    }

    @Test("the time is white on the accent capsule")
    func captionInk() throws {
        var white = 0
        for pixel in try capsulePixels(of: render(selected: true)) {
            if pixel.alpha == 255, pixel.red > 230, pixel.green > 230, pixel.blue > 230 {
                white += 1
            }
        }
        #expect(white > 30)
    }

    @Test("the capsule of the selected tile is the accent color, and the other ones are a plate")
    func capsuleColors() throws {
        let plain = render()
        let selected = render(selected: true)
        let quiet = try #require(capsule(of: plain))
        // Inside the round end, before the text.
        let column = quiet.lowerBound + 3
        let row = captionRow(of: plain)

        #expect(selected.pixel(column: column, row: row).isAccent())
        let chip = plain.pixel(column: column, row: row)
        // Six tenths of a color: it is a plate, which the glass can be seen through a little.
        #expect((140...165).contains(Int(chip.alpha)), "\(chip.alpha)")
        #expect(!chip.isAccent())
    }

    @Test("the plate is white on a light drawer and black on a dark one, whatever the glass is")
    func plateFollowsTheAppearance() throws {
        let light = render()
        let dark = render(scheme: .dark)
        let lightColumn = try #require(capsule(of: light)).lowerBound + 3
        let darkColumn = try #require(capsule(of: dark)).lowerBound + 3
        let lightPlate = light.pixel(column: lightColumn, row: captionRow(of: light))
        let darkPlate = dark.pixel(column: darkColumn, row: captionRow(of: dark))

        // The components are premultiplied: a black plate has none, and a white one has them all
        // of its alpha.
        #expect(lightPlate.red == lightPlate.alpha, "\(lightPlate)")
        #expect(darkPlate.red == 0, "\(darkPlate)")
        #expect(darkPlate.alpha > 100)
    }

    /// The relative luminance of an opaque pixel, as WCAG defines it.
    private func luminance(_ pixel: RenderedImage.Pixel) -> Double {
        func linear(_ value: UInt8) -> Double {
            let c = Double(value) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(pixel.red) + 0.7152 * linear(pixel.green)
            + 0.0722 * linear(pixel.blue)
    }

    /// The contrast ratio between the plate and the ink of the time of a tile that is not
    /// selected, with `backdrop` behind it: what the glass is, to a drawer whose glass is clear.
    private func contrast(_ scheme: ColorScheme, over backdrop: Color) throws -> Double {
        let run = try #require(capsule(of: render(scheme: scheme)))
        let image = render(scheme: scheme, behind: backdrop)
        let row = captionRow(of: image)
        let plate = luminance(image.pixel(column: run.lowerBound + 3, row: row))
        // The text is inside the margin of the capsule, and its rows are the middle of the
        // caption; it is the lightest of the pixels there on a dark plate, or the darkest.
        var ink = plate
        for rowOfText in (row - 5)...(row + 5) {
            for column in (run.lowerBound + 8)..<(run.upperBound - 8) {
                let value = luminance(image.pixel(column: column, row: rowOfText))
                ink = scheme == .dark ? max(ink, value) : min(ink, value)
            }
        }
        return (max(plate, ink) + 0.05) / (min(plate, ink) + 0.05)
    }

    @Test(
        "the time reads on its plate over a white desktop, a black one and a gray one",
        arguments: [ColorScheme.light, .dark])
    func timeReadsOverAnyDesktop(scheme: ColorScheme) throws {
        // Clear glass shows what is behind it, in either appearance, so the plate must hold the
        // text up over all of them. 4.5 is what WCAG asks of the text of a page.
        for backdrop in [Color.white, Color(white: 0.5), Color.black] {
            let ratio = try contrast(scheme, over: backdrop)
            #expect(ratio > 4.5, "\(scheme) over \(backdrop): \(ratio)")
        }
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

    @Test("the pin button has the pin of the bars on it, white on the dark square")
    func pinButtonShowsThePinOfTheBars() throws {
        let real = render(buttons: .copyPinAndDelete)
        let frame = DrawerGeometry.pinButtonFrame.offsetBy(
            dx: DrawerGeometry.rowInset, dy: DrawerGeometry.rowInset)

        // The same tile without buttons, with the square drawn by hand and the pin on it.
        let tile = DrawerTileContent(
            record: PreviewDrawer.record(secondsAgo: 120), picture: PreviewShots.plain(1).image,
            isSelected: false, buttons: .none, isChecked: false, now: now)
        let reference = try #require(
            RenderedImage(
                tile.overlay(alignment: .topLeading) {
                    EditorIconView(icon: .pin, size: DrawerTileContent.pinGlyphSize)
                        .foregroundStyle(.white)
                        .frame(width: frame.width, height: frame.height)
                        .background(
                            RoundedRectangle(
                                cornerRadius: DrawerGeometry.buttonRadius, style: .continuous
                            )
                            .fill(Color.black.opacity(DrawerTileContent.buttonOpacity))
                        )
                        .position(x: frame.midX, y: CGFloat(real.height) - frame.midY)
                }))

        #expect(real.differences(from: reference, in: frame) == 0)
        // 16 points in a square of 22: a line of 1.3 points, the weight of the symbols beside it.
        #expect(DrawerTileContent.pinGlyphSize == 16)
    }
}
