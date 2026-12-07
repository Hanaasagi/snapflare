import CoreGraphics

/// How the preview of a screenshot is laid out on a screen: how big its window is, where it
/// stands, and, for a picture too long to be shown whole, along which side it scrolls
/// (F-013 "空格预览").
///
/// Plain numbers in, plain numbers out. Screen coordinates are AppKit's: the origin is at the
/// bottom left and y grows upward. Everything is in points; a picture's size is its pixels over
/// its scale.
enum PeekGeometry {
    /// The empty space kept between the preview and the edges of the free part of the screen.
    static let margin: CGFloat = 24
    /// The smallest window. A picture smaller than this stands in the middle of it.
    static let minimumSize = CGSize(width: 160, height: 96)
    /// A picture is scrolled instead of shrunk when shrinking it to fit leaves it less than this
    /// fraction of the size it could have along its other side: a picture twice as long as the
    /// free space is still shown whole, a longer one is scrolled.
    static let shrinkLimit: CGFloat = 0.5

    /// The side along which a picture scrolls.
    enum Axis: Equatable, Sendable {
        case vertical
        case horizontal
    }

    /// The window of a preview, and the picture in it.
    struct Layout: Equatable, Sendable {
        /// The window, in screen coordinates.
        var frame: CGRect
        /// The size the whole picture is drawn at: the picture times the scale it is shown at.
        /// Larger than the window along the side the picture scrolls, and no larger than it
        /// along the other.
        var content: CGSize

        /// The side along which the picture is larger than the window; nil when all of it is in
        /// the window.
        var scrollAxis: Axis? {
            if content.height > frame.height + 0.5 { return .vertical }
            if content.width > frame.width + 0.5 { return .horizontal }
            return nil
        }
    }

    /// The window of the preview of a picture.
    ///
    /// The free space is the largest of the four parts of the visible area that the drawer does
    /// not take (above, below, left and right of it), with `margin` kept around it. The picture
    /// is shown at its actual size, or smaller to fit: it is never enlarged. A picture that would
    /// have to be shrunk to less than `shrinkLimit` of the size it could have along its other
    /// side is not shrunk but shown at that size, and scrolls along its long side; the window is
    /// then as long as the free space. The window stands on the middle line of the drawer when it
    /// is above or below it, in the middle of the free space otherwise, and moves in where there
    /// is not room.
    ///
    /// - Parameters:
    ///   - picture: The size of the picture, in points.
    ///   - visible: What the menu bar and the Dock leave of the screen.
    ///   - drawer: The window of the drawer, inside `visible`.
    static func layout(picture: CGSize, visible: CGRect, drawer: CGRect) -> Layout {
        let free = freeSpace(visible: visible, drawer: drawer)
        let space = free.rect
        let available = CGSize(
            width: max(space.width, minimumSize.width),
            height: max(space.height, minimumSize.height))

        var content = CGSize.zero
        var size = minimumSize
        if picture.width > 0, picture.height > 0 {
            let widthScale = min(1, available.width / picture.width)
            let heightScale = min(1, available.height / picture.height)
            let fit = min(widthScale, heightScale)
            if fit < max(widthScale, heightScale) * shrinkLimit {
                // Too long to be shrunk to fit: show it at the size its short side allows.
                let scale = max(widthScale, heightScale)
                content = rounded(picture, scale: scale)
                size =
                    heightScale < widthScale
                    ? CGSize(width: content.width, height: available.height)
                    : CGSize(width: available.width, height: content.height)
            } else {
                content = rounded(picture, scale: fit)
                size = content
            }
            size = CGSize(
                width: max(size.width, minimumSize.width),
                height: max(size.height, minimumSize.height))
        }

        let centerX = free.besideDrawer ? space.midX : drawer.midX
        let frame = CGRect(
            x: clamp(centerX - size.width / 2, space.minX, space.maxX - size.width),
            y: clamp(space.midY - size.height / 2, space.minY, space.maxY - size.height),
            width: size.width, height: size.height)
        return Layout(frame: inside(frame, visible), content: content)
    }

    // MARK: - Pieces

    /// The largest of the four parts of `visible` that `drawer` does not take, with the margin
    /// kept; and whether it is beside the drawer rather than above or below it.
    private static func freeSpace(
        visible: CGRect, drawer: CGRect
    ) -> (rect: CGRect, besideDrawer: Bool) {
        let parts: [(rect: CGRect, beside: Bool)] = [
            (
                CGRect(
                    x: visible.minX, y: drawer.maxY, width: visible.width,
                    height: visible.maxY - drawer.maxY), false
            ),
            (
                CGRect(
                    x: visible.minX, y: visible.minY, width: visible.width,
                    height: drawer.minY - visible.minY), false
            ),
            (
                CGRect(
                    x: visible.minX, y: visible.minY, width: drawer.minX - visible.minX,
                    height: visible.height), true
            ),
            (
                CGRect(
                    x: drawer.maxX, y: visible.minY, width: visible.maxX - drawer.maxX,
                    height: visible.height), true
            ),
        ]
        // The first of equals wins, so above the drawer comes before the others.
        let largest = parts.reduce(parts[0]) {
            area(of: $1.rect) > area(of: $0.rect) ? $1 : $0
        }
        let inset = CGRect(
            x: largest.rect.minX + margin, y: largest.rect.minY + margin,
            width: max(0, largest.rect.width - 2 * margin),
            height: max(0, largest.rect.height - 2 * margin))
        return (inset, largest.beside)
    }

    private static func area(of rect: CGRect) -> CGFloat {
        max(0, rect.width) * max(0, rect.height)
    }

    /// `picture` times `scale`, in whole points. Never more than the picture itself.
    private static func rounded(_ picture: CGSize, scale: CGFloat) -> CGSize {
        CGSize(
            width: min(picture.width, (picture.width * scale).rounded()),
            height: min(picture.height, (picture.height * scale).rounded()))
    }

    /// `value` kept between `low` and `high`; the middle of them when there is no room.
    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low > high ? (low + high) / 2 : min(max(value, low), high)
    }

    /// `frame` moved, not resized, to lie inside `bounds`, as far as it fits.
    private static func inside(_ frame: CGRect, _ bounds: CGRect) -> CGRect {
        CGRect(
            x: clamp(frame.minX, bounds.minX, bounds.maxX - frame.width),
            y: clamp(frame.minY, bounds.minY, bounds.maxY - frame.height),
            width: frame.width, height: frame.height)
    }
}
