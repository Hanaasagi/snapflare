import CoreGraphics

/// Pure geometry of the pins, the screenshots kept floating on the screen (F-105): how large a pin
/// starts, where it goes, where it may be moved to, and what happens to it when the displays
/// change. It knows nothing about windows, so plain numbers can test it.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards.
enum PinGeometry {
    /// A pin starts at the actual size of the screenshot, but at most this share of the width and
    /// of the height of the usable area.
    static let maximumShareOfWidth: CGFloat = 0.4
    static let maximumShareOfHeight: CGFloat = 0.5
    /// A pin is not smaller than this, as long as the usable area has room for it.
    static let minimumLongSide: CGFloat = 64
    static let minimumShortSide: CGFloat = 28

    /// A new pin whose corner is where another one has its own steps this far up and to the left,
    /// at most `cascadeLimit` times.
    static let cascadeStep: CGFloat = 24
    static let cascadeLimit = 6
    /// Two corners closer than this on both axes are the same corner.
    static let cascadeTolerance: CGFloat = 8

    /// When a pin is moved, at least this much of it (or all of a smaller side) stays on the
    /// display, so that there is always something to grab.
    static let keptOnDisplay: CGFloat = 48

    /// The hand-off from the thumbnail is animated when any edge moves this far.
    static let handOffAnimationThreshold: CGFloat = 8

    /// A display as the pins need it.
    struct Display: Equatable {
        /// The whole display. The menu bar is part of it, so a pointer there still belongs to it.
        var frame: CGRect
        /// Without the menu bar and the Dock, which is where a pin may be.
        var visibleFrame: CGRect
    }

    /// The corners of a pin, which resize it.
    enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight

        /// The corner across the pin, which stays where it is while this one is dragged.
        var opposite: Corner {
            switch self {
            case .topLeft: .bottomRight
            case .topRight: .bottomLeft
            case .bottomLeft: .topRight
            case .bottomRight: .topLeft
            }
        }

        /// Whether this corner is on the right, and on the top, side.
        var isRight: Bool { self == .topRight || self == .bottomRight }
        var isTop: Bool { self == .topLeft || self == .topRight }

        /// Where this corner is on `rect`.
        func point(in rect: CGRect) -> CGPoint {
            CGPoint(x: isRight ? rect.maxX : rect.minX, y: isTop ? rect.maxY : rect.minY)
        }
    }

    // MARK: Size

    /// The scales a pin can have: its width divided by the width of the screenshot in points, so
    /// 1 is the actual size. It runs from the smallest pin that is still legible to the one that
    /// fills the usable area. When the two meet in the wrong order, as for a screenshot of a
    /// thin strip, the usable area wins.
    static func scaleRange(imageSize: CGSize, usable: CGSize) -> ClosedRange<CGFloat> {
        let size = positive(imageSize)
        let upper = min(usable.width / size.width, usable.height / size.height)
        let lower = max(
            minimumLongSide / max(size.width, size.height),
            minimumShortSide / min(size.width, size.height))
        return min(lower, upper)...upper
    }

    /// The size a pin starts at for a screenshot that is `imageSize` large in points, on a display
    /// with `usable` room: the actual size, scaled down to at most 40% of the width and 50% of the
    /// height, never up, except for a screenshot too small to be seen, which is raised to
    /// `scaleRange`. The size is rounded to whole points.
    static func initialSize(imageSize: CGSize, usable: CGSize) -> CGSize {
        let size = positive(imageSize)
        let share = min(
            1,
            usable.width * maximumShareOfWidth / size.width,
            usable.height * maximumShareOfHeight / size.height)
        let range = scaleRange(imageSize: size, usable: usable)
        let scale = min(max(share, range.lowerBound), range.upperBound)
        return CGSize(
            width: min(usable.width, max(1, (size.width * scale).rounded())),
            height: min(usable.height, max(1, (size.height * scale).rounded())))
    }

    // MARK: Place

    /// Where a new pin of `size` goes: its bottom-right corner on the bottom-right corner of the
    /// `thumbnail` it comes from. While the corner of another pin in `pins` is there, it steps up
    /// and to the left, so that the pins do not hide each other completely.
    static func initialFrame(
        size: CGSize, thumbnail: CGRect, pins: [CGRect], visibleFrame: CGRect
    ) -> CGRect {
        var frame = CGRect(
            x: thumbnail.maxX - size.width, y: thumbnail.minY,
            width: size.width, height: size.height)
        var steps = 0
        while steps < cascadeLimit, pins.contains(where: { sharesCorner($0, frame) }) {
            frame.origin.x -= cascadeStep
            frame.origin.y += cascadeStep
            steps += 1
        }
        return constrained(frame, to: visibleFrame)
    }

    /// Whether the bottom-right corners of two frames are the same, within `cascadeTolerance`.
    private static func sharesCorner(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.maxX - b.maxX) < cascadeTolerance && abs(a.minY - b.minY) < cascadeTolerance
    }

    /// Whether the hand-off from the thumbnail at `from` to the pin at `to` has anything to
    /// show: when no edge moves by 8 points, the pin simply appears.
    static func needsHandOffAnimation(from: CGRect, to: CGRect) -> Bool {
        let moves = [
            abs(from.minX - to.minX), abs(from.minY - to.minY),
            abs(from.maxX - to.maxX), abs(from.maxY - to.maxY),
        ]
        return moves.contains { $0 >= handOffAnimationThreshold }
    }

    /// The frame a hand-off animation starts from: the largest rectangle with the shape of the
    /// screenshot that fits in the `thumbnail`, on its bottom-right corner, where the pin lands.
    /// The thumbnail crops a screenshot of an extreme shape, and a pin that began as the whole
    /// thumbnail would be stretched out of shape on its way.
    static func handOffStartFrame(thumbnail: CGRect, imageSize: CGSize) -> CGRect {
        let size = positive(imageSize)
        let scale = min(thumbnail.width / size.width, thumbnail.height / size.height)
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(x: thumbnail.maxX - width, y: thumbnail.minY, width: width, height: height)
    }

    // MARK: Move

    /// The frame a pin may have on a display with `visibleFrame`, nearest to the wanted `frame`:
    /// its top edge is not above the usable area, so a pin never covers the menu bar, and at least
    /// 48 points of it (or all of a smaller side) stay inside the usable area on each axis, so it
    /// cannot be lost off the edge. A frame that is allowed stays as it is.
    static func constrained(_ frame: CGRect, to visibleFrame: CGRect) -> CGRect {
        let keptWidth = min(keptOnDisplay, frame.width)
        let keptHeight = min(keptOnDisplay, frame.height)
        var result = frame
        result.origin.x = min(
            max(frame.minX, visibleFrame.minX + keptWidth - frame.width),
            visibleFrame.maxX - keptWidth)
        result.origin.y = max(frame.minY, visibleFrame.minY + keptHeight - frame.height)
        // The top edge wins over the bottom one, should a display ever be that small.
        result.origin.y = min(result.origin.y, visibleFrame.maxY - frame.height)
        return result
    }

    /// The display a point is on, the menu bar included; the nearest one for a point on none, such
    /// as the gap between two displays that are arranged diagonally; nil without displays.
    static func display(at point: CGPoint, in displays: [Display]) -> Display? {
        if let display = displays.first(where: { $0.frame.contains(point) }) {
            return display
        }
        return displays.min {
            distance(from: point, to: $0.frame) < distance(from: point, to: $1.frame)
        }
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    // MARK: Display changes

    /// What becomes of a pin at `frame` when the displays change. A pin that is where a pin may be
    /// stays. Any other, such as one that was on a display that is gone, moves as little as it can
    /// into the usable area of the display it is on or nearest to, and one larger than that area
    /// shrinks, keeping its shape, until it fits.
    static func fitted(_ frame: CGRect, in displays: [Display]) -> CGRect {
        guard
            let area = displays.map(\.visibleFrame).min(by: {
                rank($0, for: frame) < rank($1, for: frame)
            })
        else { return frame }

        var size = frame.size
        if size.width > area.width || size.height > area.height {
            let scale = min(area.width / size.width, area.height / size.height)
            size = CGSize(width: size.width * scale, height: size.height * scale)
        }
        var result = CGRect(origin: frame.origin, size: size)
        guard size != frame.size || constrained(result, to: area) != result else { return result }

        result.origin.x = min(max(result.minX, area.minX), area.maxX - size.width)
        result.origin.y = min(max(result.minY, area.minY), area.maxY - size.height)
        return result
    }

    /// Orders the usable areas for `frame`: the one it overlaps most comes first, and if it
    /// overlaps none, the nearest one.
    private static func rank(_ area: CGRect, for frame: CGRect) -> CGFloat {
        let overlap = area.intersection(frame)
        if !overlap.isNull, overlap.width > 0, overlap.height > 0 {
            return -overlap.width * overlap.height
        }
        let dx = max(area.minX - frame.maxX, frame.minX - area.maxX, 0)
        let dy = max(area.minY - frame.maxY, frame.minY - area.maxY, 0)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// A size with both sides at least one point, so that the arithmetic never divides by zero.
    private static func positive(_ size: CGSize) -> CGSize {
        CGSize(width: max(1, size.width), height: max(1, size.height))
    }
}
