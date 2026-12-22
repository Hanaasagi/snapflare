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

    /// New pins are laid out from the top-right corner of the usable area: this far from its
    /// edges, and this far from each other.
    static let layoutMargin: CGFloat = 16
    static let layoutGap: CGFloat = 12

    /// When there is no free place left, a new pin whose corner is where another one has its own
    /// steps this far down and to the left, at most `cascadeLimit` times.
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

    /// The edges of a pin, which stretch it in one direction.
    enum Edge: CaseIterable {
        case left, right, top, bottom

        /// Whether dragging this edge changes the width of the pin. The other two change its
        /// height.
        var changesWidth: Bool { self == .left || self == .right }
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

    /// Where a new pin of `size` goes among the `pins` that are on the screen already: the
    /// first place that is free, trying the top-right corner of the usable area first, then down
    /// the right edge, then column by column to the left. A place is free when the pin fits in the
    /// usable area, `layoutMargin` from its edges, and keeps `layoutGap` from every other pin. So a
    /// pin that was unpinned leaves a place for the next one, and a pin that somebody moved is kept
    /// clear of. With no free place left, the pins pile up in the top-right corner instead, each
    /// `cascadeStep` further down and to the left than the last.
    static func initialFrame(size: CGSize, pins: [CGRect], visibleFrame: CGRect) -> CGRect {
        let area = visibleFrame.insetBy(dx: layoutMargin, dy: layoutMargin)
        // A pin starts against the edge of the area, or a gap away from another pin: the places
        // for its right edge and for its top edge are these, nearest the corner first.
        let rights = ([area.maxX] + pins.map { $0.minX - layoutGap }).sorted(by: >)
        let tops = ([area.maxY] + pins.map { $0.minY - layoutGap }).sorted(by: >)
        for right in rights {
            for top in tops {
                let frame = CGRect(
                    x: right - size.width, y: top - size.height,
                    width: size.width, height: size.height)
                if isInside(frame, area), !pins.contains(where: { isTooClose($0, frame) }) {
                    return frame
                }
            }
        }
        var frame = CGRect(
            x: area.maxX - size.width, y: area.maxY - size.height,
            width: size.width, height: size.height)
        var steps = 0
        while steps < cascadeLimit, pins.contains(where: { sharesCorner($0, frame) }) {
            frame.origin.x -= cascadeStep
            frame.origin.y -= cascadeStep
            steps += 1
        }
        return constrained(frame, to: visibleFrame)
    }

    /// Tolerance for the sums of coordinates in the layout, which are not exact.
    private static let layoutTolerance: CGFloat = 0.01

    private static func isInside(_ frame: CGRect, _ area: CGRect) -> Bool {
        frame.minX >= area.minX - layoutTolerance && frame.maxX <= area.maxX + layoutTolerance
            && frame.minY >= area.minY - layoutTolerance
            && frame.maxY <= area.maxY + layoutTolerance
    }

    /// Whether `frame` is nearer to `pin` than `layoutGap`, on both axes at once.
    private static func isTooClose(_ pin: CGRect, _ frame: CGRect) -> Bool {
        let gap = layoutGap - layoutTolerance
        return frame.minX < pin.maxX + gap && pin.minX < frame.maxX + gap
            && frame.minY < pin.maxY + gap && pin.minY < frame.maxY + gap
    }

    /// Whether the top-right corners of two frames are the same, within `cascadeTolerance`.
    private static func sharesCorner(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.maxX - b.maxX) < cascadeTolerance && abs(a.maxY - b.maxY) < cascadeTolerance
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
    /// screenshot that fits in the `thumbnail`, in its middle, where the thumbnail shows the
    /// picture. The thumbnail crops a screenshot of an extreme shape, and a pin that began as the
    /// whole thumbnail would be stretched out of shape on its way.
    static func handOffStartFrame(thumbnail: CGRect, imageSize: CGSize) -> CGRect {
        let size = positive(imageSize)
        let scale = min(thumbnail.width / size.width, thumbnail.height / size.height)
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(
            x: thumbnail.midX - width / 2, y: thumbnail.midY - height / 2,
            width: width, height: height)
    }

    // MARK: Arrival

    /// How a new pin comes onto the screen.
    enum Arrival: Equatable, Sendable {
        /// From a thumbnail, or a tile of the drawer, that rests at this frame: the pin goes to
        /// the first free place in the top-right corner of the display, at the size that
        /// `initialSize` gives it, and slides there from the frame when that is far enough to see.
        case handOff(from: CGRect)
        /// Where the selection it was made from was, as large as it was (M11.4, F-020): the pin
        /// is this frame and nothing else. It is not laid out among the other pins, not kept
        /// inside the usable area and not made larger or smaller, and nothing moves.
        case inPlace(CGRect)

        /// Whether the border of the pin breathes when it appears (F-020): a pin in place is
        /// exactly where its picture was and hard to see there, and one that came from the
        /// thumbnail was watched on its way.
        var breathes: Bool {
            if case .inPlace = self { true } else { false }
        }
    }

    /// Where a new pin rests, and where its window begins.
    struct Placement: Equatable {
        /// Where the pin stays.
        var frame: CGRect
        /// Where its window is when it appears, when it has to travel to `frame` from there: nil
        /// for a pin that simply appears at `frame`.
        var start: CGRect?
    }

    /// Where the pin of an `arrival` goes, for a screenshot that is `imageSize` large in points,
    /// among the `pins` that are on the display already, on a display with `visibleFrame`
    /// usable. Only a hand-off looks at the three; a pin in place is where it was.
    static func placement(
        for arrival: Arrival, imageSize: CGSize, pins: [CGRect], visibleFrame: CGRect
    ) -> Placement {
        switch arrival {
        case .handOff(let thumbnail):
            let size = initialSize(imageSize: imageSize, usable: visibleFrame.size)
            let frame = initialFrame(size: size, pins: pins, visibleFrame: visibleFrame)
            let start = handOffStartFrame(thumbnail: thumbnail, imageSize: imageSize)
            return Placement(
                frame: frame,
                start: needsHandOffAnimation(from: start, to: frame) ? start : nil)
        case .inPlace(let frame):
            return Placement(frame: frame, start: nil)
        }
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
