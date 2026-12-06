import CoreGraphics
import Testing

@testable import SnapFlare

/// The numbers of F-013 "几何" and "位置、居中与大小": what the drawer is made of, where it
/// goes and how its row of tiles is counted.
@Suite("DrawerGeometry")
struct DrawerGeometryTests {
    /// The owner's own screen: 1470 × 956 points, with a menu bar of 38 at the top.
    private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
    /// Its usable area when the Dock hides itself.
    private let noDock = CGRect(x: 0, y: 0, width: 1470, height: 918)

    // MARK: - Sizes

    @Test("the drawer is 167 high: 10 + 6 + 112 + 7 + 18 + 6 + 8")
    func height() {
        #expect(DrawerGeometry.cellHeight == 137)
        #expect(DrawerGeometry.height == 167)
        #expect(DrawerGeometry.pitch == 188)
        #expect(DrawerGeometry.rowStart == 20)
        #expect(DrawerGeometry.cellOriginY == 14)
    }

    @Test(
        "the row is n × 176 + (n − 1) × 12 + 2 × 6 + 2 × 14 wide",
        arguments: [(1, 216.0), (2, 404.0), (3, 592.0), (6, 1156.0), (7, 1344.0), (300, 56428.0)])
    func contentWidth(count: Int, expected: CGFloat) {
        #expect(DrawerGeometry.contentWidth(count: count) == expected)
    }

    @Test("an empty row has no width")
    func noContent() {
        #expect(DrawerGeometry.contentWidth(count: 0) == 0)
    }

    // MARK: - Place

    @Test(
        "the drawer is as wide as its tiles, up to 1280 on this screen",
        arguments: [(1, 216.0), (3, 592.0), (6, 1156.0), (7, 1280.0), (500, 1280.0)])
    func widthOnTheOwnersScreen(count: Int, expected: CGFloat) {
        #expect(DrawerGeometry.width(count: count, screen: screen, visible: noDock) == expected)
    }

    @Test("it is centered on the whole screen, 16 above the bottom of the usable area")
    func centered() {
        let frame = DrawerGeometry.frame(count: 3, screen: screen, visible: noDock)
        #expect(frame == CGRect(x: 439, y: 16, width: 592, height: 167))
        #expect(frame.midX == screen.midX)
    }

    @Test("one tile makes a drawer one tile wide")
    func oneTile() {
        let frame = DrawerGeometry.frame(count: 1, screen: screen, visible: noDock)
        #expect(frame.width == 216)
        #expect(frame.midX == screen.midX)
    }

    @Test("without a tile it is the empty card, in the middle too")
    func emptyCard() {
        let frame = DrawerGeometry.frame(count: 0, screen: screen, visible: noDock)
        #expect(frame == CGRect(x: 535, y: 16, width: 400, height: 136))
    }

    @Test("a Dock below lifts the drawer and does not move it sideways")
    func dockBelow() {
        let visible = CGRect(x: 0, y: 80, width: 1470, height: 838)
        let frame = DrawerGeometry.frame(count: 7, screen: screen, visible: visible)
        #expect(frame.minY == 96)
        #expect(frame.midX == screen.midX)
    }

    @Test(
        "a Dock at the left or at the right leaves the drawer in the middle of the screen",
        arguments: [
            CGRect(x: 63, y: 0, width: 1407, height: 918),
            CGRect(x: 0, y: 0, width: 1407, height: 918),
        ])
    func dockAtASide(visible: CGRect) {
        let frame = DrawerGeometry.frame(count: 20, screen: screen, visible: visible)
        #expect(frame.midX == screen.midX)
        #expect(frame.width == 1280)
        #expect(frame.minY == 16)
    }

    @Test(
        "a wide Dock at either side narrows the drawer by what it takes on both sides",
        arguments: [
            CGRect(x: 100, y: 0, width: 1370, height: 918),
            CGRect(x: 0, y: 0, width: 1370, height: 918),
        ])
    func wideDock(visible: CGRect) {
        let frame = DrawerGeometry.frame(count: 20, screen: screen, visible: visible)
        // 1470 − 2 × (16 + 100)
        #expect(frame.width == 1238)
        #expect(frame.midX == screen.midX)
        #expect(DrawerGeometry.capacity(viewport: frame.width) == 6)
    }

    @Test(
        "the limit is 70 % of the screen between 1280 and 2200",
        arguments: [
            (1280.0, 1248.0), (1470.0, 1280.0), (1512.0, 1280.0), (1920.0, 1344.0),
            (2560.0, 1792.0), (3008.0, 2105.0), (3440.0, 2200.0), (5120.0, 2200.0),
        ])
    func widthLimit(screenWidth: CGFloat, expected: CGFloat) {
        let screen = CGRect(x: 0, y: 0, width: screenWidth, height: 1000)
        #expect(DrawerGeometry.widthLimit(screen: screen, visible: screen) == expected)
    }

    @Test("a screen that does not start at 0 is centered on its own middle")
    func secondScreen() {
        let second = CGRect(x: 1470, y: -200, width: 2560, height: 1440)
        let visible = CGRect(x: 1470, y: -200, width: 2560, height: 1402)
        let frame = DrawerGeometry.frame(count: 500, screen: second, visible: visible)
        #expect(frame.width == 1792)
        #expect(frame.midX == second.midX)
        #expect(frame.minY == -184)
    }

    @Test("a screen too narrow for one tile still gets one")
    func tinyScreen() {
        let tiny = CGRect(x: 0, y: 0, width: 200, height: 400)
        #expect(DrawerGeometry.width(count: 5, screen: tiny, visible: tiny) == 216)
    }

    // MARK: - The row

    @Test("tiles start 20 from the left and are 188 apart")
    func tilePlaces() {
        #expect(DrawerGeometry.tileMinX(0) == 20)
        #expect(DrawerGeometry.tileMaxX(0) == 196)
        #expect(DrawerGeometry.tileMinX(1) == 208)
        #expect(DrawerGeometry.tileMinX(6) == 1148)
    }

    @Test("the cell of a tile moves with the offset")
    func cell() {
        #expect(
            DrawerGeometry.cellFrame(2, offset: 100)
                == CGRect(x: 296, y: 14, width: 176, height: 137)
        )
    }

    @Test(
        "how many tiles fit",
        arguments: [
            (1280.0, 6), (1270.0, 6), (1238.0, 6), (1156.0, 6), (1155.0, 5), (592.0, 3),
            (216.0, 1), (100.0, 1), (0.0, 1), (2200.0, 11),
        ])
    func capacity(viewport: CGFloat, expected: Int) {
        #expect(DrawerGeometry.capacity(viewport: viewport) == expected)
    }

    @Test("a page is what fits, less one", arguments: [(1280.0, 5), (592.0, 2), (216.0, 1)])
    func pageStep(viewport: CGFloat, expected: Int) {
        #expect(DrawerGeometry.pageStep(viewport: viewport) == expected)
    }

    @Test("how far the row scrolls")
    func maxOffset() {
        #expect(DrawerGeometry.maxOffset(count: 7, viewport: 1280) == 64)
        #expect(DrawerGeometry.maxOffset(count: 300, viewport: 1280) == 55148)
        #expect(DrawerGeometry.maxOffset(count: 3, viewport: 592) == 0)
        #expect(DrawerGeometry.maxOffset(count: 3, viewport: 1280) == 0)
        #expect(DrawerGeometry.maxOffset(count: 0, viewport: 1280) == 0)
    }

    @Test("an offset is kept between the start and the end")
    func clamped() {
        #expect(DrawerGeometry.clamped(-5, count: 7, viewport: 1280) == 0)
        #expect(DrawerGeometry.clamped(30, count: 7, viewport: 1280) == 30)
        #expect(DrawerGeometry.clamped(500, count: 7, viewport: 1280) == 64)
        #expect(DrawerGeometry.clamped(500, count: 2, viewport: 1280) == 0)
    }

    @Test("a tile is fully visible when both its edges are in the viewport")
    func fullyVisibleTile() {
        // The sixth tile of seven ends at 1136, the seventh at 1324, in a viewport of 1280.
        #expect(DrawerGeometry.isFullyVisible(5, offset: 0, viewport: 1280))
        #expect(!DrawerGeometry.isFullyVisible(6, offset: 0, viewport: 1280))
        #expect(DrawerGeometry.isFullyVisible(6, offset: 64, viewport: 1280))
        #expect(!DrawerGeometry.isFullyVisible(0, offset: 64, viewport: 1280))
        // Exactly touching the edges counts.
        #expect(DrawerGeometry.isFullyVisible(0, offset: 20, viewport: 176))
        #expect(!DrawerGeometry.isFullyVisible(0, offset: 21, viewport: 176))
    }

    @Test("the fully visible tiles are a run of them")
    func fullyVisibleRun() {
        #expect(DrawerGeometry.fullyVisible(count: 7, offset: 0, viewport: 1280) == 0...5)
        #expect(DrawerGeometry.fullyVisible(count: 7, offset: 64, viewport: 1280) == 1...6)
        #expect(DrawerGeometry.fullyVisible(count: 3, offset: 0, viewport: 592) == 0...2)
        // Scrolled to between two tiles: the first one is cut at the left, the one after the
        // sixth is cut at the right.
        #expect(DrawerGeometry.fullyVisible(count: 20, offset: 100, viewport: 1280) == 1...6)
        #expect(DrawerGeometry.fullyVisible(count: 0, offset: 0, viewport: 1280) == nil)
        #expect(DrawerGeometry.fullyVisible(count: 5, offset: 0, viewport: 100) == nil)
    }

    @Test("the nearest fully visible tile is the one itself, or the closest end of the run")
    func nearest() {
        let run = (count: 20, offset: CGFloat(1000), viewport: CGFloat(1280))
        // At 1000, tile 5 starts at 960, tile 6 at 1148, tile 11 ends at 2264 and tile 12 at 2452:
        // the viewport shows 1000 … 2280.
        let range = DrawerGeometry.fullyVisible(
            count: run.count, offset: run.offset, viewport: run.viewport)
        #expect(range == 6...11)
        for (index, expected) in [(0, 6), (5, 6), (6, 6), (8, 8), (11, 11), (12, 11), (19, 11)] {
            #expect(
                DrawerGeometry.nearestFullyVisible(
                    to: index, count: run.count, offset: run.offset, viewport: run.viewport)
                    == expected, "index \(index)")
        }
        #expect(
            DrawerGeometry.nearestFullyVisible(to: 0, count: 5, offset: 0, viewport: 100) == nil)
    }

    @Test("the tiles to draw are the ones in the viewport, and more on both sides when asked")
    func visibleRange() {
        #expect(DrawerGeometry.visibleRange(count: 7, offset: 0, viewport: 1280) == 0..<7)
        #expect(DrawerGeometry.visibleRange(count: 300, offset: 0, viewport: 1280) == 0..<7)
        #expect(
            DrawerGeometry.visibleRange(count: 300, offset: 0, viewport: 1280, overscan: 2) == 0..<9
        )
        #expect(DrawerGeometry.visibleRange(count: 0, offset: 0, viewport: 1280) == 0..<0)
        // At the end, the range stops at the last tile.
        #expect(DrawerGeometry.visibleRange(count: 7, offset: 64, viewport: 1280) == 0..<7)
        #expect(
            DrawerGeometry.visibleRange(count: 300, offset: 55148, viewport: 1280, overscan: 3)
                == 290..<300)
    }

    @Test("the range holds exactly the tiles that show, at every offset")
    func visibleRangeMatchesWhatShows() {
        let count = 40
        let viewport: CGFloat = 1280
        for step in 0...400 {
            let offset = DrawerGeometry.clamped(
                CGFloat(step) * 18.5, count: count, viewport: viewport)
            let showing = (0..<count).filter {
                DrawerGeometry.tileMaxX($0) > offset
                    && DrawerGeometry.tileMinX($0) < offset + viewport
            }
            let range = DrawerGeometry.visibleRange(
                count: count, offset: offset, viewport: viewport)
            #expect(Array(range) == showing, "offset \(offset)")
        }
    }

    @Test("a tile is revealed 22 from the edge it came in at, and left alone when it is clear")
    func reveal() {
        // A tile that is in view with room to spare does not move the row.
        #expect(DrawerGeometry.revealOffset(for: 3, current: 0, count: 20, viewport: 1280) == 0)
        // The seventh tile ends at 1324: 22 from the right edge is 1324 − 1258.
        #expect(DrawerGeometry.revealOffset(for: 6, current: 0, count: 20, viewport: 1280) == 66)
        // Back to the left: tile 6 starts at 1148; at offset 1148 it is on the edge.
        #expect(
            DrawerGeometry.revealOffset(for: 6, current: 1148, count: 20, viewport: 1280) == 1126)
        // The ends are never overscrolled.
        #expect(DrawerGeometry.revealOffset(for: 0, current: 500, count: 20, viewport: 1280) == 0)
        #expect(
            DrawerGeometry.revealOffset(for: 19, current: 0, count: 20, viewport: 1280)
                == DrawerGeometry.maxOffset(count: 20, viewport: 1280))
    }

    @Test("a revealed tile is fully visible, whatever the start and the tile")
    func revealedTilesShow() {
        let count = 30
        let viewport: CGFloat = 1280
        for index in 0..<count {
            for start in stride(from: CGFloat(0), through: 4000, by: 313) {
                let current = DrawerGeometry.clamped(start, count: count, viewport: viewport)
                let target = DrawerGeometry.revealOffset(
                    for: index, current: current, count: count, viewport: viewport)
                #expect(
                    DrawerGeometry.isFullyVisible(index, offset: target, viewport: viewport),
                    "tile \(index) from \(current)")
            }
        }
    }

    @Test("a point finds its tile, and nothing in a gap, in an inset or outside the cells")
    func hitTest() {
        // Tile 0 spans 20…196, tile 1 starts at 208; the cells span 14…151 from the bottom.
        #expect(DrawerGeometry.index(at: CGPoint(x: 100, y: 80), offset: 0, count: 3) == 0)
        #expect(DrawerGeometry.index(at: CGPoint(x: 20, y: 14), offset: 0, count: 3) == 0)
        #expect(DrawerGeometry.index(at: CGPoint(x: 196, y: 151), offset: 0, count: 3) == 0)
        #expect(DrawerGeometry.index(at: CGPoint(x: 202, y: 80), offset: 0, count: 3) == nil)
        #expect(DrawerGeometry.index(at: CGPoint(x: 208, y: 80), offset: 0, count: 3) == 1)
        #expect(DrawerGeometry.index(at: CGPoint(x: 10, y: 80), offset: 0, count: 3) == nil)
        #expect(DrawerGeometry.index(at: CGPoint(x: 100, y: 5), offset: 0, count: 3) == nil)
        #expect(DrawerGeometry.index(at: CGPoint(x: 100, y: 160), offset: 0, count: 3) == nil)
        // Past the last tile.
        #expect(DrawerGeometry.index(at: CGPoint(x: 700, y: 80), offset: 0, count: 3) == nil)
        // The offset moves the tiles under the point.
        #expect(DrawerGeometry.index(at: CGPoint(x: 100, y: 80), offset: 188, count: 3) == 1)
        #expect(DrawerGeometry.index(at: CGPoint(x: 5, y: 80), offset: 188, count: 3) == 0)
    }

    // MARK: - Inside a tile

    @Test("the picture is at the top of the cell and the label under it")
    func cellLayout() {
        #expect(DrawerGeometry.pictureFrame == CGRect(x: 0, y: 25, width: 176, height: 112))
        #expect(DrawerGeometry.captionFrame == CGRect(x: 0, y: 0, width: 176, height: 18))
        #expect(DrawerGeometry.pictureFrame.maxY == DrawerGeometry.cellHeight)
    }

    @Test("the buttons are 22 square and 4 apart, in the top right corner: Copy, Pin, Delete")
    func buttonFrames() {
        #expect(DrawerGeometry.deleteButtonFrame == CGRect(x: 148, y: 109, width: 22, height: 22))
        #expect(DrawerGeometry.pinButtonFrame == CGRect(x: 122, y: 109, width: 22, height: 22))
        #expect(DrawerGeometry.copyButtonFrame == CGRect(x: 96, y: 109, width: 22, height: 22))
        let frames = [
            DrawerGeometry.copyButtonFrame, DrawerGeometry.pinButtonFrame,
            DrawerGeometry.deleteButtonFrame,
        ]
        for (left, right) in zip(frames, frames.dropFirst()) {
            #expect(!left.intersects(right))
            #expect(right.minX - left.maxX == DrawerGeometry.buttonSpacing)
        }
        #expect(DrawerGeometry.pictureFrame.contains(DrawerGeometry.copyButtonFrame))
    }

    @Test("the picture of a tile is in its cell, with the row scrolled as it is")
    func pictureInTheDrawer() {
        // Tile 0 starts at 20, the cells start 14 from the bottom, and the picture is 25 up.
        #expect(
            DrawerGeometry.pictureFrameInDrawer(0, offset: 0)
                == CGRect(x: 20, y: 39, width: 176, height: 112))
        #expect(
            DrawerGeometry.pictureFrameInDrawer(2, offset: 100)
                == CGRect(x: 296, y: 39, width: 176, height: 112))
        for index in 0..<4 {
            #expect(
                DrawerGeometry.cellFrame(index, offset: 50)
                    .contains(DrawerGeometry.pictureFrameInDrawer(index, offset: 50)))
        }
    }

    @Test("the ring of the selection is 3 thick and 2 outside the picture")
    func ring() {
        // The line is centered on the frame: 2 + 1.5 outside the picture on every side.
        #expect(
            DrawerGeometry.selectionRingFrame
                == CGRect(x: -3.5, y: 21.5, width: 183, height: 119))
        #expect(DrawerGeometry.selectionWidth == 3)
    }

    @Test("a press is on a button only where the tile shows one")
    func targets() {
        let copy = CGPoint(x: 105, y: 118)
        let pin = CGPoint(x: 130, y: 118)
        let delete = CGPoint(x: 160, y: 118)
        let body = CGPoint(x: 60, y: 60)
        #expect(DrawerGeometry.target(at: copy, buttons: .copyPinAndDelete) == .copy)
        #expect(DrawerGeometry.target(at: pin, buttons: .copyPinAndDelete) == .pin)
        #expect(DrawerGeometry.target(at: delete, buttons: .copyPinAndDelete) == .delete)
        #expect(DrawerGeometry.target(at: body, buttons: .copyPinAndDelete) == .body)
        // A record that cannot be read has the delete button only, where it always is.
        #expect(DrawerGeometry.target(at: copy, buttons: .deleteOnly) == .body)
        #expect(DrawerGeometry.target(at: pin, buttons: .deleteOnly) == .body)
        #expect(DrawerGeometry.target(at: delete, buttons: .deleteOnly) == .delete)
        // No button shows: the whole tile is the body.
        #expect(DrawerGeometry.target(at: copy, buttons: .none) == .body)
        #expect(DrawerGeometry.target(at: pin, buttons: .none) == .body)
        #expect(DrawerGeometry.target(at: delete, buttons: .none) == .body)
    }
}
