import CoreGraphics

/// Where the card of the permission guide goes, next to the window of System Settings (F-017).
/// Pure values, in the coordinates of the screen (the origin at the bottom left of the primary
/// display, as `NSScreen` and `NSWindow` have them), except where a function says it takes
/// those of the window server.
enum PermissionGuideGeometry {
    /// The card is this wide, in points, in every state: the window of System Settings is a fixed
    /// 723 points wide, so the width is not worked out from it. How high the card is depends on
    /// what it says, in which language, and the controller measures it.
    static let cardWidth: CGFloat = 420
    /// The space between the card and the window, and the least space between the card and the
    /// edge of the usable area of the display.
    static let gap: CGFloat = 8
    static let inset: CGFloat = 12
    /// How much more room a place that the card left needs, to have it back (see `place`).
    static let hysteresis: CGFloat = 24
    /// How far the tip of the card, which points at the window, reaches beyond the card.
    static let tipHeight: CGFloat = 6

    /// Where the card is, from the window. The tip points at the window, except inside it.
    enum Placement: Equatable {
        /// Right below the window, with the right edges lined up.
        case below
        /// To the right of the window, with the top edges lined up.
        case right
        /// To the left of the window, with the top edges lined up.
        case left
        /// Inside the window, at its bottom: the card covers a part of it. The last resort.
        case inside
    }

    /// A display, as plain values: its frame, and the part of it that is not taken by the menu
    /// bar or the Dock.
    struct Display: Equatable {
        var frame: CGRect
        var visibleFrame: CGRect
    }

    struct Result: Equatable {
        let frame: CGRect
        let placement: Placement
    }

    /// A frame of the window server, whose origin is the top left of the primary display and
    /// whose y grows downwards, in the coordinates of the screen. `primaryHeight` is the height
    /// of the primary display.
    static func screenFrame(fromWindowServer frame: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    /// The usable area of the display that `window` is on: the one that holds its center, or the
    /// main one (the first) when there is none, as with a window that was dragged almost off the
    /// screen. Nil only when there are no displays.
    static func visibleFrame(for window: CGRect, in displays: [Display]) -> CGRect? {
        let center = CGPoint(x: window.midX, y: window.midY)
        return (displays.first { $0.frame.contains(center) } ?? displays.first)?.visibleFrame
    }

    /// Where the card goes, `size` large, for the window `window` on a display whose usable area
    /// is `visible`, given where the card was last (`previous`, nil for the first time). The
    /// card is as wide as `cardWidth` and as high as its text needs.
    ///
    /// The places, from the one that is liked best: right below the window, to its right, to its
    /// left, and inside it. The first of them that has room is taken, each with `gap` between it
    /// and the window and `inset` from the edge of `visible`. The card is always brought inside
    /// `visible`, and put on whole points.
    ///
    /// A window that is dragged slowly past the edge of the room would make the card jump back and
    /// forth: it has room below at 130 points, not at 129 (for a card 110 points high). So the place that the card is in stays
    /// as long as it has room, and a place that is liked better is taken back only when there is
    /// `hysteresis` points more than it needs.
    static func place(
        size: CGSize, window: CGRect, visible: CGRect, previous: Placement? = nil
    ) -> Result {
        let order: [Placement] = [.below, .right, .left, .inside]
        func fits(_ placement: Placement, extra: CGFloat) -> Bool {
            switch placement {
            case .below:
                return window.minY - gap - size.height >= visible.minY + inset + extra
            case .right:
                return window.maxX + gap + size.width <= visible.maxX - inset - extra
            case .left:
                return window.minX - gap - size.width >= visible.minX + inset + extra
            case .inside:
                return true
            }
        }

        let chosen: Placement
        if let previous, fits(previous, extra: 0) {
            let liked = order.prefix { $0 != previous }
            chosen = liked.first { fits($0, extra: hysteresis) } ?? previous
        } else {
            chosen = order.first { fits($0, extra: 0) } ?? .inside
        }

        func clampX(_ x: CGFloat) -> CGFloat {
            min(max(x, visible.minX + inset), visible.maxX - size.width - inset)
        }
        func clampY(_ y: CGFloat) -> CGFloat {
            min(max(y, visible.minY + inset), visible.maxY - size.height - inset)
        }
        let origin: CGPoint
        switch chosen {
        case .below:
            origin = CGPoint(
                x: clampX(window.maxX - size.width), y: clampY(window.minY - gap - size.height))
        case .right:
            origin = CGPoint(x: clampX(window.maxX + gap), y: clampY(window.maxY - size.height))
        case .left:
            origin = CGPoint(
                x: clampX(window.minX - gap - size.width), y: clampY(window.maxY - size.height))
        case .inside:
            origin = CGPoint(
                x: clampX(window.maxX - size.width - inset), y: clampY(window.minY + inset))
        }
        let frame = CGRect(
            origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
        return Result(frame: frame, placement: chosen)
    }

    /// The frame of the window that holds the card: the card, and on the side that faces the
    /// window the band in which its tip is. Inside the window there is no tip.
    static func panelFrame(forCard card: CGRect, placement: Placement) -> CGRect {
        switch placement {
        case .below:
            return CGRect(
                x: card.minX, y: card.minY, width: card.width, height: card.height + tipHeight)
        case .right:
            return CGRect(
                x: card.minX - tipHeight, y: card.minY, width: card.width + tipHeight,
                height: card.height)
        case .left:
            return CGRect(
                x: card.minX, y: card.minY, width: card.width + tipHeight, height: card.height)
        case .inside:
            return card
        }
    }
}
