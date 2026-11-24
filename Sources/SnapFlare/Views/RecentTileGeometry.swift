import CoreGraphics

/// Pure geometry of one tile in the list of recent screenshots: where its picture is, where its
/// three buttons are, and what a point of the tile hits. It knows nothing about views, so plain
/// numbers can test it. See F-010.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards. The tile's
/// own bounds include the space around its picture; the buttons sit in that frame's top right
/// corner, not the picture's.
enum RecentTileGeometry {
    /// Where a tile is in the list: the newest screenshot is the hero, the others are cells.
    enum Style: Equatable, Sendable {
        case hero
        case cell
    }

    /// What a point of a tile hits.
    enum Target: Equatable, Sendable {
        case edit
        case copy
        case delete
        /// Anywhere else on the tile: where a click opens the editor, as Edit does, and where a
        /// drag starts.
        case body
    }

    /// The buttons a tile shows. A hovered tile shows all three, a tile at rest none, and a
    /// damaged tile only Delete, which it always shows: there is nothing else to do with it.
    struct Buttons: OptionSet, Sendable {
        let rawValue: Int

        static let copy = Buttons(rawValue: 1 << 0)
        static let delete = Buttons(rawValue: 1 << 1)
        static let edit = Buttons(rawValue: 1 << 2)
    }

    /// The picture of the hero is this tall and shows the whole screenshot.
    static let heroPictureHeight: CGFloat = 164
    /// The picture of a cell has this shape and shows the middle of the screenshot.
    static let cellAspectRatio: CGFloat = 104.0 / 66.0
    /// The gap between two cells of the strip.
    static let stripSpacing: CGFloat = 4
    /// A press this close to a button counts as a press on it. Keep it below half the gap between
    /// two buttons, so that their areas never overlap.
    static let buttonHitSlop: CGFloat = 1

    /// The space between the edge of the tile and its picture.
    static func pictureInset(for style: Style) -> CGFloat {
        style == .hero ? 5 : 3
    }

    static func buttonDiameter(for style: Style) -> CGFloat {
        style == .hero ? 22 : 18
    }

    /// How far the buttons are from the top and the right edge of the tile.
    static func buttonInset(for style: Style) -> CGFloat {
        style == .hero ? 8 : 5
    }

    static func buttonSpacing(for style: Style) -> CGFloat {
        style == .hero ? 4 : 3
    }

    /// The picture inside a tile that has `bounds`.
    static func pictureFrame(for style: Style, in bounds: CGRect) -> CGRect {
        let inset = pictureInset(for: style)
        let width = bounds.width - 2 * inset
        let height = style == .hero ? heroPictureHeight : width / cellAspectRatio
        return CGRect(
            x: bounds.minX + inset, y: bounds.maxY - inset - height, width: width, height: height)
    }

    /// Delete is the button in the corner.
    static func deleteButtonFrame(for style: Style, in bounds: CGRect) -> CGRect {
        let diameter = buttonDiameter(for: style)
        let inset = buttonInset(for: style)
        return CGRect(
            x: bounds.maxX - inset - diameter, y: bounds.maxY - inset - diameter,
            width: diameter, height: diameter)
    }

    /// Copy is next to Delete, on its left. A tile that only has Delete does not move it.
    static func copyButtonFrame(for style: Style, in bounds: CGRect) -> CGRect {
        deleteButtonFrame(for: style, in: bounds)
            .offsetBy(dx: -(buttonDiameter(for: style) + buttonSpacing(for: style)), dy: 0)
    }

    /// Edit is next to Copy, on its left, the third of the three.
    static func editButtonFrame(for style: Style, in bounds: CGRect) -> CGRect {
        copyButtonFrame(for: style, in: bounds)
            .offsetBy(dx: -(buttonDiameter(for: style) + buttonSpacing(for: style)), dy: 0)
    }

    /// What a press at `point` hits on a tile that shows `buttons`, or nil outside of the tile. A
    /// button that is not shown is not there: the press hits the tile's body.
    static func target(
        at point: CGPoint, style: Style, in bounds: CGRect, buttons: Buttons
    ) -> Target? {
        guard bounds.contains(point) else { return nil }
        func hit(_ frame: CGRect) -> Bool {
            frame.insetBy(dx: -buttonHitSlop, dy: -buttonHitSlop).contains(point)
        }
        if buttons.contains(.delete), hit(deleteButtonFrame(for: style, in: bounds)) {
            return .delete
        }
        if buttons.contains(.copy), hit(copyButtonFrame(for: style, in: bounds)) {
            return .copy
        }
        if buttons.contains(.edit), hit(editButtonFrame(for: style, in: bounds)) {
            return .edit
        }
        return .body
    }
}
