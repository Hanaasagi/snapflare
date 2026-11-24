import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The drawing of a tile against the geometry the mouse handling uses. The picture and the two
/// buttons are drawn by SwiftUI and clicked by AppKit, so where each is drawn has to be where
/// `RecentTileGeometry` says it is. These tests render the tile and look at its pixels.
@MainActor
@Suite("RecentTileContent")
struct RecentTileContentTests {
    private func render(
        _ item: RecentItem, style: RecentTileGeometry.Style, hovering: Bool = false,
        copied: Bool = false
    ) throws -> (RenderedImage, CGRect) {
        let width: CGFloat = style == .hero ? 340 : 82
        let rendering = try #require(
            RenderedImage(
                RecentTileContent(
                    item: item, style: style, now: RecentFixtures.moment, isHovering: hovering,
                    isCopied: copied
                )
                .frame(width: width)))
        return (rendering, CGRect(x: 0, y: 0, width: rendering.width, height: rendering.height))
    }

    /// A readable item whose picture is plain white, so that anything dark on it is a button.
    private func whiteItem(width: Int = 3024, height: Int = 1964) -> RecentItem {
        let shot = PreviewShots.plain(1)
        return RecentItem(
            id: RecentFixtures.id(), capturedAt: RecentFixtures.moment,
            details: RecentItem.Details(
                pixelWidth: width, pixelHeight: height, scale: 2, thumbnail: shot.image))
    }

    private var damagedItem: RecentItem {
        RecentItem(id: RecentFixtures.id(), capturedAt: RecentFixtures.moment, details: nil)
    }

    /// A point inside a button's frame, away from its symbol in the middle and from its rounded
    /// corners: the middle of its left edge.
    private func insideEdge(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + 2.5, y: frame.midY)
    }

    // MARK: Buttons

    /// Where a third button would be, on the left of Copy. Edit was a button there until
    /// 2026-11-24; a click on the picture edits, so the corner has two buttons and no more.
    private func leftOfCopy(for style: RecentTileGeometry.Style, in bounds: CGRect) -> CGRect {
        let step =
            RecentTileGeometry.buttonDiameter(for: style)
            + RecentTileGeometry.buttonSpacing(for: style)
        return RecentTileGeometry.copyButtonFrame(for: style, in: bounds).offsetBy(dx: -step, dy: 0)
    }

    @Test(
        "a hovered tile draws both buttons where the geometry puts them, and nothing left of them",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func hoveredButtons(style: RecentTileGeometry.Style) throws {
        let (rendering, bounds) = try render(whiteItem(), style: style, hovering: true)

        let copy = RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
        let delete = RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)
        let third = leftOfCopy(for: style, in: bounds)

        #expect(rendering.pixel(at: insideEdge(of: copy)).isDark)
        #expect(rendering.pixel(at: insideEdge(of: delete)).isDark)
        // Between the buttons, and on both sides of the pair, it is the picture.
        let gap = CGPoint(x: (copy.maxX + delete.minX) / 2, y: copy.midY)
        #expect(rendering.pixel(at: gap).isWhite)
        #expect(rendering.pixel(at: CGPoint(x: copy.minX - 3, y: copy.midY)).isWhite)
        #expect(rendering.pixel(at: CGPoint(x: delete.maxX + 0.5, y: delete.midY)).isWhite)
        #expect(rendering.pixel(at: CGPoint(x: copy.midX, y: copy.minY - 3)).isWhite)
        // No third button: where it would be is the picture.
        #expect(rendering.pixel(at: insideEdge(of: third)).isWhite)
        #expect(rendering.pixel(at: CGPoint(x: third.midX, y: third.midY)).isWhite)
    }

    /// How many pixels in the middle of a button are light: its symbol, which is white on the
    /// dark button.
    private func symbolPixels(in rendering: RenderedImage, of frame: CGRect) -> Int {
        let inner = frame.insetBy(dx: 4, dy: 4)
        let firstRow = rendering.height - Int(inner.maxY.rounded(.up))
        let lastRow = rendering.height - Int(inner.minY.rounded(.down))
        let columns = Int(inner.minX.rounded(.down))..<Int(inner.maxX.rounded(.up))
        var count = 0
        for row in firstRow..<lastRow {
            for column in columns where rendering.pixel(column: column, row: row).red > 200 {
                count += 1
            }
        }
        return count
    }

    @Test(
        "each of the two buttons has a symbol on it, so that none is an empty one",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func symbols(style: RecentTileGeometry.Style) throws {
        let (rendering, bounds) = try render(whiteItem(), style: style, hovering: true)

        for frame in [
            RecentTileGeometry.copyButtonFrame(for: style, in: bounds),
            RecentTileGeometry.deleteButtonFrame(for: style, in: bounds),
        ] {
            #expect(symbolPixels(in: rendering, of: frame) > 5)
        }
    }

    @Test(
        "a tile at rest draws no buttons",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func restingTile(style: RecentTileGeometry.Style) throws {
        let (rendering, bounds) = try render(whiteItem(), style: style)

        let copy = RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
        let delete = RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)

        #expect(rendering.pixel(at: insideEdge(of: copy)).isWhite)
        #expect(rendering.pixel(at: insideEdge(of: delete)).isWhite)
    }

    @Test("after a copy the Copy button is still where it was")
    func copiedButton() throws {
        let (rendering, bounds) = try render(
            whiteItem(), style: .hero, hovering: true, copied: true)

        let copy = RecentTileGeometry.copyButtonFrame(for: .hero, in: bounds)

        #expect(rendering.pixel(at: insideEdge(of: copy)).isDark)
    }

    @Test("after a copy the Copy button shows a checkmark in place of the copy symbol")
    func copiedSymbol() throws {
        let (plain, bounds) = try render(whiteItem(), style: .hero, hovering: true)
        let (copied, _) = try render(whiteItem(), style: .hero, hovering: true, copied: true)

        let copy = RecentTileGeometry.copyButtonFrame(for: .hero, in: bounds)

        #expect(copied.differences(from: plain, in: copy) > 10)
    }

    @Test(
        "a hovered tile has a faint highlight behind it, and a tile at rest has none",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func hoverHighlight(style: RecentTileGeometry.Style) throws {
        let (resting, bounds) = try render(whiteItem(), style: style)
        let (hovered, _) = try render(whiteItem(), style: style, hovering: true)

        // At the left edge of the tile, outside the picture: only the highlight is drawn there.
        let edge = CGPoint(x: 1.5, y: bounds.midY)
        #expect(resting.pixel(at: edge).isEmpty)
        #expect(!hovered.pixel(at: edge).isEmpty)
    }

    @Test(
        "a damaged tile draws Delete whether it is hovered or not, and has no Copy",
        arguments: [RecentTileGeometry.Style.hero, .cell], [false, true])
    func damagedButtons(style: RecentTileGeometry.Style, hovering: Bool) throws {
        let (rendering, bounds) = try render(damagedItem, style: style, hovering: hovering)

        let copy = RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
        let delete = RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)

        #expect(rendering.pixel(at: insideEdge(of: delete)).isDark)
        #expect(!rendering.pixel(at: insideEdge(of: copy)).isDark)
    }

    // MARK: Picture

    @Test(
        "the picture is drawn where the geometry puts it",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func pictureFrame(style: RecentTileGeometry.Style) throws {
        let (rendering, bounds) = try render(whiteItem(), style: style)
        let picture = RecentTileGeometry.pictureFrame(for: style, in: bounds)

        // Inside its corners the picture covers its whole frame, and nothing is drawn outside.
        #expect(rendering.pixel(at: CGPoint(x: picture.midX, y: picture.midY)).isWhite)
        #expect(rendering.pixel(at: CGPoint(x: picture.minX + 3, y: picture.midY)).alpha == 255)
        #expect(rendering.pixel(at: CGPoint(x: picture.maxX - 3, y: picture.midY)).alpha == 255)
        #expect(rendering.pixel(at: CGPoint(x: picture.midX, y: picture.maxY - 3)).alpha == 255)
        #expect(rendering.pixel(at: CGPoint(x: picture.midX, y: picture.minY + 3)).alpha == 255)
        #expect(rendering.pixel(at: CGPoint(x: picture.minX - 2, y: picture.midY)).alpha == 0)
        #expect(rendering.pixel(at: CGPoint(x: picture.maxX + 1, y: picture.midY)).alpha == 0)
        #expect(rendering.pixel(at: CGPoint(x: picture.midX, y: picture.maxY + 2)).alpha == 0)
        #expect(rendering.pixel(at: CGPoint(x: picture.midX, y: picture.minY - 2)).alpha == 0)
    }

    @Test(
        "the picture has rounded corners",
        arguments: [
            RecentTileGeometry.Style.hero, .cell,
        ])
    func roundedCorners(style: RecentTileGeometry.Style) throws {
        let (rendering, bounds) = try render(whiteItem(), style: style)
        let picture = RecentTileGeometry.pictureFrame(for: style, in: bounds)

        let left = Int(picture.minX)
        let top = rendering.height - Int(picture.maxY.rounded())
        // The corner pixel is outside the curve, a few pixels along the edge are not.
        #expect(rendering.pixel(column: left, row: top).isEmpty)
        #expect(!rendering.pixel(column: left + 8, row: top).isEmpty)
        #expect(!rendering.pixel(column: left, row: top + 8).isEmpty)
    }

    @Test("the hero shows the whole thumbnail, a cell fills its box and cuts off the rest")
    func heroFitsAndCellFills() throws {
        // A wide thumbnail, red on its left half and blue on its right half, 7.2 : 1.
        let wide = RecentItem(
            id: RecentFixtures.id(), capturedAt: RecentFixtures.moment,
            details: RecentItem.Details(
                pixelWidth: 720, pixelHeight: 100, scale: 2,
                thumbnail: TestImages.redBlue(width: 720, height: 100)))
        let (hero, heroBounds) = try render(wide, style: .hero)
        let (cell, cellBounds) = try render(wide, style: .cell)
        let heroPicture = RecentTileGeometry.pictureFrame(for: .hero, in: heroBounds)
        let cellPicture = RecentTileGeometry.pictureFrame(for: .cell, in: cellBounds)

        // Hero: the thumbnail is as wide as the box and 46 points tall in the middle of its 164.
        // Its left end is red and its right end blue, and the box above it is neither.
        let heroLeft = hero.pixel(at: CGPoint(x: heroPicture.minX + 8, y: heroPicture.midY))
        let heroRight = hero.pixel(at: CGPoint(x: heroPicture.maxX - 8, y: heroPicture.midY))
        let above = hero.pixel(at: CGPoint(x: heroPicture.minX + 40, y: heroPicture.maxY - 12))
        #expect(heroLeft.red > 200 && heroLeft.blue < 60)
        #expect(heroRight.blue > 200 && heroRight.red < 60)
        #expect(abs(Int(above.red) - Int(above.blue)) < 30)

        // Cell: the thumbnail fills the box, so it is cut off at both ends and the box is red on
        // its left and blue on its right, from top to bottom.
        let cellLeft = cell.pixel(at: CGPoint(x: cellPicture.minX + 6, y: cellPicture.midY))
        let cellRight = cell.pixel(at: CGPoint(x: cellPicture.maxX - 6, y: cellPicture.midY))
        let cellTop = cell.pixel(at: CGPoint(x: cellPicture.minX + 6, y: cellPicture.maxY - 5))
        #expect(cellLeft.red > 200 && cellLeft.blue < 60)
        #expect(cellRight.blue > 200 && cellRight.red < 60)
        #expect(cellTop.red > 200 && cellTop.blue < 60)
    }
}
