import CoreGraphics

/// Pure geometry of the recents drawer: how large it is, where it goes on a screen, the arithmetic
/// of its row of tiles and the layout inside a tile. It knows nothing about windows or views, so
/// plain numbers can test it. See F-013.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards. An offset is
/// how far the row is scrolled to the left: 0 shows the first tile at the left edge.
enum DrawerGeometry {
    // MARK: - Sizes

    /// The picture of a tile, in points (the medium size of F-013).
    static let tileWidth: CGFloat = 176
    static let tileHeight: CGFloat = 112
    /// The gap between two tiles.
    static let tileSpacing: CGFloat = 12
    /// The label under a picture: its height, and how far it is from the picture.
    static let captionHeight: CGFloat = 18
    static let captionGap: CGFloat = 7
    /// A picture with its label.
    static let cellHeight = tileHeight + captionGap + captionHeight

    /// The room between the row and the edge of the container: at the sides, at the top and at
    /// the bottom.
    static let sideInset: CGFloat = 14
    static let topInset: CGFloat = 10
    static let bottomInset: CGFloat = 8
    /// The room between the tiles and the edge of the row.
    static let rowInset: CGFloat = 6

    /// The height of the drawer: 10 + 6 + 112 + 7 + 18 + 6 + 8.
    static let height = topInset + rowInset + cellHeight + rowInset + bottomInset

    /// The card that says there is nothing here yet.
    static let emptySize = CGSize(width: 400, height: 136)

    // MARK: - Place

    /// How far the drawer keeps from the bottom edge of the usable area, and from the left and
    /// right edge of the screen (more than that where the Dock is).
    static let margin: CGFloat = 16
    /// The narrowest and the widest the room for the row may be: `0.70 × the screen`, between
    /// these two (the owner's choice, 2026-12-05).
    static let widthFloor: CGFloat = 1280
    static let widthCeiling: CGFloat = 2200
    static let widthShare: CGFloat = 0.70

    /// How far the Dock, or whatever else takes room, has taken from the left or the right side
    /// of the screen: the larger of the two.
    static func sideInsets(screen: CGRect, visible: CGRect) -> CGFloat {
        max(0, visible.minX - screen.minX, screen.maxX - visible.maxX)
    }

    /// The widest the drawer may be on this screen: `clamp(0.70 × width, 1280, 2200)`, and never
    /// wider than what is left of the width when both sides give way to the Dock, whichever side
    /// it is on, so that the drawer stays in the middle of the screen.
    static func widthLimit(screen: CGRect, visible: CGRect) -> CGFloat {
        let policy = min(max(widthShare * screen.width, widthFloor), widthCeiling)
        let room = screen.width - 2 * (margin + sideInsets(screen: screen, visible: visible))
        return min(policy, room).rounded(.down)
    }

    /// The width of a drawer of `count` tiles: as wide as its tiles, up to the limit, and never
    /// narrower than one tile.
    static func width(count: Int, screen: CGRect, visible: CGRect) -> CGFloat {
        max(
            contentWidth(count: 1),
            min(contentWidth(count: count), widthLimit(screen: screen, visible: visible)))
    }

    /// Where the drawer goes on a screen that is `screen` and, without the menu bar and the Dock,
    /// `visible`: in the middle of the whole screen, `margin` above the bottom of the usable
    /// area. With no tile it is the card that says so.
    static func frame(count: Int, screen: CGRect, visible: CGRect) -> CGRect {
        let size =
            count > 0
            ? CGSize(width: width(count: count, screen: screen, visible: visible), height: height)
            : emptySize
        return CGRect(
            x: screen.midX - size.width / 2, y: visible.minY + margin, width: size.width,
            height: size.height)
    }

    // MARK: - The row

    /// The distance from one tile to the next.
    static let pitch = tileWidth + tileSpacing
    /// Where the first tile starts in the row, in the row's own coordinates.
    static let rowStart = sideInset + rowInset
    /// Where the cells start from the bottom of the drawer.
    static let cellOriginY = bottomInset + rowInset
    /// How far a scroll that brings a tile into view leaves it from the edge.
    static let revealMargin: CGFloat = 22

    /// The width of the row of `count` tiles, with its insets.
    static func contentWidth(count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return CGFloat(count) * pitch - tileSpacing + 2 * rowStart
    }

    /// The farthest the row of `count` tiles can be scrolled in a viewport that is `viewport` wide.
    static func maxOffset(count: Int, viewport: CGFloat) -> CGFloat {
        max(0, contentWidth(count: count) - viewport)
    }

    /// `offset`, kept within what can be scrolled.
    static func clamped(_ offset: CGFloat, count: Int, viewport: CGFloat) -> CGFloat {
        min(max(0, offset), maxOffset(count: count, viewport: viewport))
    }

    /// The left and right edge of a tile in the row.
    static func tileMinX(_ index: Int) -> CGFloat {
        rowStart + CGFloat(index) * pitch
    }

    static func tileMaxX(_ index: Int) -> CGFloat {
        tileMinX(index) + tileWidth
    }

    /// The cell of a tile (its picture and its label) in the drawer, with the row scrolled by
    /// `offset`.
    static func cellFrame(_ index: Int, offset: CGFloat) -> CGRect {
        CGRect(x: tileMinX(index) - offset, y: cellOriginY, width: tileWidth, height: cellHeight)
    }

    /// The picture of a tile in the drawer, with the row scrolled by `offset`. A nudge of the row
    /// moves it a little further while it lasts; whoever needs where it is drawn now adds that.
    static func pictureFrameInDrawer(_ index: Int, offset: CGFloat) -> CGRect {
        let cell = cellFrame(index, offset: offset)
        return pictureFrame.offsetBy(dx: cell.minX, dy: cell.minY)
    }

    /// How many tiles fit into a viewport that is `viewport` wide, when the row is scrolled to
    /// its start. At least one.
    static func capacity(viewport: CGFloat) -> Int {
        max(1, Int(((viewport - 2 * rowStart + tileSpacing) / pitch).rounded(.down)))
    }

    /// How many tiles Option and an arrow key jump: a page, less the one that stays in sight.
    static func pageStep(viewport: CGFloat) -> Int {
        max(1, capacity(viewport: viewport) - 1)
    }

    /// Whether the whole tile is in the viewport.
    static func isFullyVisible(_ index: Int, offset: CGFloat, viewport: CGFloat) -> Bool {
        tileMinX(index) - offset >= 0 && tileMaxX(index) - offset <= viewport
    }

    /// The tiles of which at least a part is in the viewport, and `overscan` more on both sides,
    /// for a view that makes ready what is about to scroll in.
    static func visibleRange(
        count: Int, offset: CGFloat, viewport: CGFloat, overscan: Int = 0
    ) -> Range<Int> {
        guard count > 0 else { return 0..<0 }
        // The first tile whose right edge is past the left edge of the viewport, and the last
        // whose left edge is before its right edge.
        let first = Int(((offset - rowStart - tileWidth) / pitch).rounded(.down)) + 1
        let last = Int(((offset + viewport - rowStart) / pitch).rounded(.up)) - 1
        let lower = min(max(0, first - overscan), count)
        let upper = min(max(lower, last + 1 + overscan), count)
        return lower..<upper
    }

    /// The tiles that are in the viewport as a whole. Nil when no tile is, which only happens in
    /// a viewport that is narrower than a tile.
    static func fullyVisible(count: Int, offset: CGFloat, viewport: CGFloat) -> ClosedRange<Int>? {
        let candidates = visibleRange(count: count, offset: offset, viewport: viewport)
        let whole = candidates.filter { isFullyVisible($0, offset: offset, viewport: viewport) }
        guard let first = whole.first, let last = whole.last else { return nil }
        return first...last
    }

    /// The tile that is fully visible and nearest to `index`: `index` itself when it is one.
    static func nearestFullyVisible(
        to index: Int, count: Int, offset: CGFloat, viewport: CGFloat
    ) -> Int? {
        guard let range = fullyVisible(count: count, offset: offset, viewport: viewport) else {
            return nil
        }
        return min(max(index, range.lowerBound), range.upperBound)
    }

    /// The offset that brings a tile into view, `revealMargin` away from the edge it came from.
    /// `current` when the tile is far enough from both edges already.
    static func revealOffset(
        for index: Int, current: CGFloat, count: Int, viewport: CGFloat
    ) -> CGFloat {
        var target = current
        if tileMinX(index) - current < revealMargin {
            target = tileMinX(index) - revealMargin
        } else if tileMaxX(index) - current > viewport - revealMargin {
            target = tileMaxX(index) - viewport + revealMargin
        }
        return clamped(target, count: count, viewport: viewport)
    }

    /// The tile under a point of the drawer, with the row scrolled by `offset`. Nil in a gap
    /// between two tiles, in the insets and outside the cells.
    static func index(at point: CGPoint, offset: CGFloat, count: Int) -> Int? {
        guard point.y >= cellOriginY, point.y <= cellOriginY + cellHeight else { return nil }
        let x = point.x + offset - rowStart
        guard x >= 0 else { return nil }
        let index = Int((x / pitch).rounded(.down))
        guard index < count, x - CGFloat(index) * pitch <= tileWidth else { return nil }
        return index
    }

    // MARK: - Inside a tile

    /// Where things are in the cell of a tile, in the cell's own coordinates.
    ///
    /// The picture is at the top and the label below it, so a tile's size is `tileWidth` by
    /// `cellHeight`.
    static let pictureFrame = CGRect(
        x: 0, y: captionHeight + captionGap, width: tileWidth, height: tileHeight)
    static let captionFrame = CGRect(x: 0, y: 0, width: tileWidth, height: captionHeight)
    /// The corner radius of the picture. It is concentric with the corner of the drawer at the
    /// top, where the room is least: the drawer's 26 less the 16 points of `topInset + rowInset`.
    static let pictureRadius: CGFloat = 10

    /// The buttons that show over the picture: this large, this far from its top and right
    /// edges, and this far from each other.
    static let buttonSize: CGFloat = 22
    static let buttonInset: CGFloat = 6
    static let buttonSpacing: CGFloat = 4
    static let buttonRadius: CGFloat = 6

    /// The ring of the selected tile: this thick, and this far outside the picture.
    static let selectionWidth: CGFloat = 3
    static let selectionGap: CGFloat = 2

    /// The buttons a tile shows.
    enum Buttons: Equatable, Sendable {
        case none
        /// A record that cannot be read can only be deleted.
        case deleteOnly
        case copyPinAndDelete
    }

    /// What a press on a tile means.
    enum Target: Equatable, Sendable {
        case body
        case copy
        case pin
        case delete
    }

    /// The delete button is the rightmost one, whatever else shows.
    static var deleteButtonFrame: CGRect {
        CGRect(
            x: pictureFrame.maxX - buttonInset - buttonSize,
            y: pictureFrame.maxY - buttonInset - buttonSize, width: buttonSize, height: buttonSize)
    }

    /// The pin button is on the left of the delete button.
    static var pinButtonFrame: CGRect {
        deleteButtonFrame.offsetBy(dx: -(buttonSize + buttonSpacing), dy: 0)
    }

    /// The copy button is on the left of the pin button: Copy, Pin, Delete.
    static var copyButtonFrame: CGRect {
        pinButtonFrame.offsetBy(dx: -(buttonSize + buttonSpacing), dy: 0)
    }

    /// The middle of the line of the selection ring: half its width outside the gap.
    static var selectionRingFrame: CGRect {
        let outset = selectionGap + selectionWidth / 2
        return pictureFrame.insetBy(dx: -outset, dy: -outset)
    }

    /// What a press at `point` of the cell does, given the buttons the tile shows.
    static func target(at point: CGPoint, buttons: Buttons) -> Target {
        switch buttons {
        case .none:
            return .body
        case .deleteOnly:
            return deleteButtonFrame.contains(point) ? .delete : .body
        case .copyPinAndDelete:
            if deleteButtonFrame.contains(point) { return .delete }
            if pinButtonFrame.contains(point) { return .pin }
            return copyButtonFrame.contains(point) ? .copy : .body
        }
    }
}
