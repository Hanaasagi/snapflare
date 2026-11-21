import SwiftUI
import Testing

@testable import SnapFlare

/// The layout of the list, with tiles that only draw: the hero across the width of the popover
/// and a strip of four columns under it. The tiles are white, so that a white pixel is a
/// picture.
@MainActor
@Suite("RecentShotsList")
struct RecentShotsListTests {
    /// The width of the list in the popover: 360 without 6 points of padding on each side.
    private let width: CGFloat = 348

    /// What the list asked its tiles to draw.
    private final class Asked {
        var hero: [String] = []
        var cells: [String] = []
    }

    private func whiteItem(secondsAfter seconds: TimeInterval) -> RecentItem {
        RecentItem(
            id: RecentFixtures.id(secondsAfter: seconds),
            capturedAt: RecentFixtures.moment + seconds,
            details: RecentItem.Details(
                pixelWidth: 3024, pixelHeight: 1964, scale: 2,
                thumbnail: PreviewShots.plain(1).image))
    }

    /// The items of a list, newest first.
    private func items(count: Int) -> [RecentItem] {
        (0..<count).map { whiteItem(secondsAfter: TimeInterval(count - $0)) }
    }

    private func render(_ items: [RecentItem], asked: Asked = Asked()) throws -> RenderedImage {
        try #require(
            RenderedImage(
                RecentShotsList(
                    items: items,
                    clear: {},
                    tile: { item, style in
                        let _ = {
                            switch style {
                            case .hero: asked.hero.append(item.id)
                            case .cell: asked.cells.append(item.id)
                            }
                        }()
                        RecentTileContent(item: item, style: style, now: RecentFixtures.moment)
                    }
                )
                .frame(width: width)))
    }

    /// The columns of the pictures in the row of the strip, which is the second run of white
    /// rows in a column that goes through the first cell.
    private func stripRuns(of image: RenderedImage) throws -> [Range<Int>] {
        let rows = image.runs(inColumn: 4 + 3 + 10, where: \.isWhite)
        #expect(rows.count == 2)
        let row = try #require(rows.last).lowerBound + (rows.last?.count ?? 0) / 2
        return image.runs(inRow: row, where: \.isWhite)
    }

    @Test("the list is as wide as it is offered, and the hero fills it inside its inset")
    func heroWidth() throws {
        let image = try render(items(count: 1))

        #expect(image.width == 348)
        // The hero tile is 340 wide from 4 points in, and its picture 5 points inside that: from
        // 9 to 339. The first and the last column of the picture are its border.
        let rows = image.runs(inColumn: 100, where: \.isWhite)
        let row = try #require(rows.first).lowerBound + 10
        #expect(image.runs(inRow: row, where: \.isWhite) == [10..<338])
        // The picture of the hero is 164 points tall, and its border is the first and the last
        // of them.
        #expect(rows.first?.count == 164 - 2)
    }

    @Test("a strip of four cells is four equal columns with 4 points between them")
    func fullStrip() throws {
        let image = try render(items(count: 5))

        // Each cell is (340 - 3 * 4) / 4 = 82 wide, with its picture 3 points in and the border
        // inside the picture. The cells start at 4, 90, 176 and 262.
        #expect(try stripRuns(of: image) == [8..<82, 94..<168, 180..<254, 266..<340])
    }

    @Test("with fewer than four cells each is as wide as in a full strip, and the rest is empty")
    func shortStrip() throws {
        let image = try render(items(count: 3))

        #expect(try stripRuns(of: image) == [8..<82, 94..<168])
    }

    @Test("two screenshots are a hero and one cell")
    func oneCell() throws {
        let image = try render(items(count: 2))

        #expect(try stripRuns(of: image) == [8..<82])
    }

    @Test("one screenshot has a hero and no strip")
    func onlyAHero() throws {
        let image = try render(items(count: 1))

        #expect(image.runs(inColumn: 4 + 3 + 10, where: \.isWhite).count == 1)
    }

    @Test("the newest screenshot is the hero and the others are the cells, in order")
    func heroIsTheNewest() throws {
        let shown = items(count: 5)
        let asked = Asked()

        _ = try render(shown, asked: asked)

        #expect(asked.hero.last == shown[0].id)
        #expect(Set(asked.hero).count == 1)
        #expect(Array(asked.cells.suffix(4)) == shown.dropFirst().map(\.id))
    }
}
