import CoreGraphics

/// Where the layer of the attributes goes, and what it looks like (M10.4, ADR-041).
///
/// The layer is a card with a small caret, which shows the attributes of the tool that is on. It
/// is a window of its own, so that it can be outside the editor window and not cover the canvas:
/// above the bar, with the caret on its lower edge pointing at the button of the tool. When
/// there is no room above, because the editor window is at the top of the screen, it goes under
/// the button instead, and covers the canvas, with the caret on its upper edge.
///
/// This is all arithmetic on rectangles in the coordinates of the screen (y up), so the rules are
/// tested without a window.
enum AttributeLayerGeometry {
    /// Which side of the button the layer is on.
    enum Edge: Equatable, Sendable {
        /// The layer is above the button, and its caret on its lower edge.
        case above
        /// The layer is under the button, and its caret on its upper edge.
        case below
    }

    /// Where the layer goes.
    struct Placement: Equatable, Sendable {
        /// The frame of the whole layer, the caret included, on the screen.
        var frame: CGRect
        /// Where the tip of the caret is, from the left edge of the layer.
        var caretX: CGFloat
        var edge: Edge
    }

    /// The card, without the caret.
    static let cardHeight: CGFloat = 40
    static let cornerRadius: CGFloat = 10
    /// The caret is a triangle on the edge of the card.
    static let caretWidth: CGFloat = 14
    static let caretHeight: CGFloat = 7
    /// The whole layer is as high as the card and the caret.
    static var layerHeight: CGFloat { cardHeight + caretHeight }
    /// How far the tip of the caret is from the button it points at.
    static let tipGap: CGFloat = 3
    /// How near to the left and the right edge of the editor window the layer may come.
    static let windowMargin: CGFloat = 8
    /// How near to the edge of the screen's visible area the layer may come.
    static let screenMargin: CGFloat = 4
    /// How near to a corner of the card the caret may be: beyond the rounding of the corner, and
    /// half of the caret.
    static var caretInset: CGFloat { cornerRadius + caretWidth / 2 }

    /// Where the layer of `size` goes for the button at `anchor`, in the window at `window`, on a
    /// display whose usable part is `visible`: all in the coordinates of the screen.
    ///
    /// It goes on the side of the button that `preferred` says when it fits there: above, when its
    /// upper edge is not past the visible area less `screenMargin`; under, when its lower edge is
    /// not past it less the same. When it does not fit there it goes to the other side, as far as
    /// the visible area lets it be: a card asked for under the button goes above when there is no
    /// room under, even if above is tight too, so it does not sit on the bar it belongs to. The
    /// editor window has no reason to prefer the lower side and takes the default; the bar of the
    /// editing in place asks for each side and chooses between the two places
    /// (`QuickEditGeometry.cardPlacement`, F-014).
    ///
    /// Sideways its middle is the middle of the button, kept within the window less
    /// `windowMargin` on each side (at the left edge when the window is narrower than the layer),
    /// and then within the visible area less `screenMargin`. The caret stays on the middle of the
    /// button, as far as the corners of the card let it.
    static func place(
        anchor: CGRect, window: CGRect, visible: CGRect, size: CGSize,
        prefers preferred: Edge = .above
    ) -> Placement {
        let aboveY = anchor.maxY + tipGap
        let belowY = anchor.minY - tipGap - size.height
        let fitsAbove = aboveY + size.height <= visible.maxY - screenMargin
        let fitsBelow = belowY >= visible.minY + screenMargin
        let edge: Edge
        switch preferred {
        case .above: edge = fitsAbove ? .above : .below
        case .below: edge = fitsBelow ? .below : .above
        }
        var y: CGFloat
        switch edge {
        case .above:
            y = clamped(
                aboveY, visible.minY + screenMargin, visible.maxY - screenMargin - size.height)
        case .below:
            y = clamped(
                belowY, visible.minY + screenMargin, visible.maxY - screenMargin - size.height)
        }

        var x = anchor.midX - size.width / 2
        x = clamped(x, window.minX + windowMargin, window.maxX - windowMargin - size.width)
        x = clamped(x, visible.minX + screenMargin, visible.maxX - screenMargin - size.width)

        let caretX = clamped(anchor.midX - x, caretInset, size.width - caretInset)
        return Placement(
            frame: CGRect(x: x, y: y, width: size.width, height: size.height), caretX: caretX,
            edge: edge)
    }

    /// The same placement with another height, keeping the edge next to the button put: under
    /// the button the top stays, above the button the bottom stays. Only the far edge stretches,
    /// so a height change can never move the card across its button.
    static func withHeight(_ placement: Placement, height: CGFloat) -> Placement {
        var placed = placement
        if placed.edge == .above {
            placed.frame.origin.y = placed.frame.maxY - height
        }
        placed.frame.size.height = height
        return placed
    }

    /// `value` between `low` and `high`; `low` when there is no room between them.
    private static func clamped(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), max(low, high))
    }

    /// The outline of the layer in a rectangle of `size`, in the coordinates of a view with the
    /// origin at the top left: the card with rounded corners, and the caret on its lower edge
    /// (`.above`) or its upper edge (`.below`), one line all the way round. The caret is a triangle
    /// of `caretWidth` and `caretHeight` with its tip `caretX` from the left.
    static func outline(size: CGSize, edge: Edge, caretX: CGFloat) -> CGPath {
        let radius = cornerRadius
        let half = caretWidth / 2
        let cardTop: CGFloat = edge == .above ? 0 : caretHeight
        let cardBottom = cardTop + size.height - caretHeight
        let left: CGFloat = 0
        let right = size.width
        let path = CGMutablePath()
        // Along the top of the card, the corners, the sides, and the caret in its edge, clockwise.
        path.move(to: CGPoint(x: left + radius, y: cardTop))
        if edge == .below {
            path.addLine(to: CGPoint(x: caretX - half, y: cardTop))
            path.addLine(to: CGPoint(x: caretX, y: 0))
            path.addLine(to: CGPoint(x: caretX + half, y: cardTop))
        }
        path.addLine(to: CGPoint(x: right - radius, y: cardTop))
        path.addArc(
            center: CGPoint(x: right - radius, y: cardTop + radius), radius: radius,
            startAngle: -.pi / 2, endAngle: 0, clockwise: false)
        path.addLine(to: CGPoint(x: right, y: cardBottom - radius))
        path.addArc(
            center: CGPoint(x: right - radius, y: cardBottom - radius), radius: radius,
            startAngle: 0, endAngle: .pi / 2, clockwise: false)
        if edge == .above {
            path.addLine(to: CGPoint(x: caretX + half, y: cardBottom))
            path.addLine(to: CGPoint(x: caretX, y: cardBottom + caretHeight))
            path.addLine(to: CGPoint(x: caretX - half, y: cardBottom))
        }
        path.addLine(to: CGPoint(x: left + radius, y: cardBottom))
        path.addArc(
            center: CGPoint(x: left + radius, y: cardBottom - radius), radius: radius,
            startAngle: .pi / 2, endAngle: .pi, clockwise: false)
        path.addLine(to: CGPoint(x: left, y: cardTop + radius))
        path.addArc(
            center: CGPoint(x: left + radius, y: cardTop + radius), radius: radius,
            startAngle: .pi, endAngle: -.pi / 2, clockwise: false)
        path.closeSubpath()
        return path
    }
}
