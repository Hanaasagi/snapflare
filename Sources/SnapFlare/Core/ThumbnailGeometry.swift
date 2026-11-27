import CoreGraphics

/// Pure geometry of the thumbnail that appears after a screenshot: how large it is, where it goes
/// and where its buttons are. It knows nothing about windows, so plain numbers can test it.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards.
enum ThumbnailGeometry {
    /// The box a screenshot is fitted into, in points.
    static let maxSize = CGSize(width: 200, height: 130)
    /// Neither side of the thumbnail is shorter than this.
    static let minimumSide: CGFloat = 56
    /// The gap between the thumbnail and the right and bottom edges of the usable area.
    static let margin: CGFloat = 16
    /// How far the mouse has to move from where it went down before the press is a drag.
    static let dragThreshold: CGFloat = 4

    /// The close button as it is drawn: a circle this wide, this far from the top and right edges.
    static let closeButtonDiameter: CGFloat = 20
    static let closeButtonInset: CGFloat = 6
    /// The button is small, so clicks within this distance around it count as well. Keep it below
    /// `closeButtonInset`, which keeps the area inside the thumbnail.
    static let closeButtonHitSlop: CGFloat = 4

    /// The pin button is as large as the close button, and this far to the left of it (F-105).
    static let pinButtonGap: CGFloat = 4

    /// The size of the thumbnail for a screenshot that is `pointSize` large on its display.
    ///
    /// The screenshot is scaled down to fit the box, never up. Then a side shorter than
    /// `minimumSide` is raised to it, which wins over "never up": the picture is drawn to fill the
    /// box, centered and cropped, so extreme shapes lose their edges instead of being stretched.
    static func boxSize(for pointSize: CGSize) -> CGSize {
        let scale = min(1, maxSize.width / pointSize.width, maxSize.height / pointSize.height)
        return CGSize(
            width: max(minimumSide, (pointSize.width * scale).rounded()),
            height: max(minimumSide, (pointSize.height * scale).rounded()))
    }

    /// Where a thumbnail of `size` goes on a display whose usable area (without the menu bar and
    /// the Dock) is `visibleFrame`: the bottom-right corner, `margin` away from both edges.
    static func frame(size: CGSize, in visibleFrame: CGRect) -> CGRect {
        CGRect(
            x: visibleFrame.maxX - margin - size.width,
            y: visibleFrame.minY + margin,
            width: size.width,
            height: size.height)
    }

    /// The close button in the thumbnail's own coordinates, for a thumbnail with `bounds`.
    static func closeButtonFrame(in bounds: CGRect) -> CGRect {
        CGRect(
            x: bounds.maxX - closeButtonInset - closeButtonDiameter,
            y: bounds.maxY - closeButtonInset - closeButtonDiameter,
            width: closeButtonDiameter,
            height: closeButtonDiameter)
    }

    /// Where a click closes the thumbnail: the button plus a margin around it, which on the side of
    /// the pin button is half of the gap between them, so that the two areas meet and do not overlap.
    static func closeButtonHitArea(in bounds: CGRect) -> CGRect {
        let drawn = closeButtonFrame(in: bounds)
        let towardsPin = pinButtonGap / 2
        return CGRect(
            x: drawn.minX - towardsPin, y: drawn.minY - closeButtonHitSlop,
            width: drawn.width + towardsPin + closeButtonHitSlop,
            height: drawn.height + 2 * closeButtonHitSlop)
    }

    /// The pin button in the thumbnail's own coordinates: left of the close button.
    static func pinButtonFrame(in bounds: CGRect) -> CGRect {
        closeButtonFrame(in: bounds).offsetBy(dx: -(closeButtonDiameter + pinButtonGap), dy: 0)
    }

    /// Where a click pins the thumbnail: the button plus a margin around it, which on the side of
    /// the close button is half of the gap between them.
    static func pinButtonHitArea(in bounds: CGRect) -> CGRect {
        let drawn = pinButtonFrame(in: bounds)
        let towardsClose = pinButtonGap / 2
        return CGRect(
            x: drawn.minX - closeButtonHitSlop, y: drawn.minY - closeButtonHitSlop,
            width: drawn.width + closeButtonHitSlop + towardsClose,
            height: drawn.height + 2 * closeButtonHitSlop)
    }

    /// How the badge that says the screenshot was copied looks.
    enum BadgeStyle: Equatable {
        /// A check mark and "Copied".
        case text
        /// A check mark in a circle.
        case checkOnly
        /// Nothing: the pointer is over a thumbnail with no room for the badge beside the buttons.
        case hidden
    }

    /// A thumbnail at least this wide has room for the words: with the pin and close buttons on
    /// the right, the badge is then 8 points or more from them, in English, whose "Copied" is the
    /// wider badge (70 points; "已复制" is 64).
    static let badgeTextMinimumWidth: CGFloat = 136
    /// Below this the circle of the check mark would come within 4 points of the pin button.
    static let badgeCheckMinimumWidth: CGFloat = 80

    /// How the badge looks on a thumbnail that is `width` wide. The pointer being over it brings the
    /// two buttons, which the badge makes room for or, on the smallest thumbnails, gives way to.
    static func badgeStyle(width: CGFloat, isHovering: Bool) -> BadgeStyle {
        if width >= badgeTextMinimumWidth { return .text }
        if width >= badgeCheckMinimumWidth || !isHovering { return .checkOnly }
        return .hidden
    }

    /// The least a thumbnail has to be for the hint to click to edit in its middle: wide enough
    /// for the words, and high enough for the pill to be below the badge and the close button,
    /// which take the top 28 points.
    static let editHintMinimumSize = CGSize(width: 120, height: 80)

    /// Whether a thumbnail of `size` has room for the hint to click to edit.
    static func showsEditHint(in size: CGSize) -> Bool {
        size.width >= editHintMinimumSize.width && size.height >= editHintMinimumSize.height
    }

    /// Whether a press that began at `start` and is now at `current` has become a drag.
    static func isDrag(from start: CGPoint, to current: CGPoint) -> Bool {
        let dx = current.x - start.x
        let dy = current.y - start.y
        return (dx * dx + dy * dy).squareRoot() > dragThreshold
    }
}
