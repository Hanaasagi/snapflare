import CoreGraphics

/// Where the badges of the QR codes and their cards go (F-019, M11.3): arithmetic on rectangles, so
/// that the views stay thin and the rules are tested without one.
///
/// All of it is in the points of one view, with the origin at its top left: the overlay that holds
/// the badges, and the cards under them. The code is a rectangle there, where the picture puts
/// it; its badge is a square of the same size at every zoom.
enum QRCodeGeometry {
    /// The side of a badge, in points: as large as a button of the bars.
    static let badgeSide: CGFloat = 28
    /// The side of the badge of a small code. Less than this and it can hardly be hit.
    static let smallestBadgeSide: CGFloat = 20
    /// How much of the smaller side of a code a badge is at most, so that a small code is not
    /// covered by the badge that is on it.
    private static let badgeShare: CGFloat = 0.45
    /// How much room the card keeps from the badge.
    static let cardGap: CGFloat = 8
    /// How much room the card keeps from the edge of what it is shown in.
    static let cardMargin: CGFloat = 8
    /// How far the outline of a code is outside the code.
    static let outlineOutset: CGFloat = 4
    /// How much a code may stick out of the part that is kept and still be in it, in points: the
    /// part that is kept is on whole pixels, the code is where the detector said.
    private static let keptTolerance: CGFloat = 1

    /// The side of the badge on a code of `size`: the standard one, less for a code that is small.
    static func badgeSide(forCode size: CGSize) -> CGFloat {
        let wanted = (min(size.width, size.height) * badgeShare).rounded()
        return min(badgeSide, max(smallestBadgeSide, wanted))
    }

    /// The badge on the code at `code`: a square in the middle of what can be seen of it in
    /// `visible`, on whole points so that it is sharp, and kept inside `visible`. Nil when none of
    /// the code can be seen.
    static func badgeFrame(forCode code: CGRect, visible: CGRect) -> CGRect? {
        let seen = code.intersection(visible)
        guard !seen.isNull, seen.width > 0, seen.height > 0 else { return nil }
        let side = min(badgeSide(forCode: code.size), visible.width, visible.height)
        let x = min(max((seen.midX - side / 2).rounded(), visible.minX), visible.maxX - side)
        let y = min(max((seen.midY - side / 2).rounded(), visible.minY), visible.maxY - side)
        return CGRect(x: x, y: y, width: side, height: side)
    }

    /// The outline that shows which code a badge is on, while the pointer is on the badge: the
    /// code, and a little more. (PARKED, outline round the code under the pointer: nothing draws
    /// it now, see `QRCodeOutlineView`.)
    static func outlineFrame(forCode code: CGRect) -> CGRect {
        code.insetBy(dx: -outlineOutset, dy: -outlineOutset)
    }

    /// Whether `code` is in `region`: the part of the picture that is kept. A code that is cut by
    /// the edge of it cannot be read from what is left, so it has no badge.
    static func isKept(_ code: CGRect, in region: CGRect) -> Bool {
        region.insetBy(dx: -keptTolerance, dy: -keptTolerance).contains(code)
    }

    /// Where the card of a badge is: under it, in the middle of it, as far as `bounds` allows; over
    /// it when there is no room under; and kept inside `bounds` at its sides. A card that is larger
    /// than `bounds` is cut to it. On whole points.
    ///
    /// - Parameters:
    ///   - size: What the card asks for.
    ///   - badge: The badge it belongs to.
    ///   - bounds: What the card is kept in: the part of the view that can be seen.
    static func cardFrame(size: CGSize, badge: CGRect, within bounds: CGRect) -> CGRect {
        let area = bounds.insetBy(dx: cardMargin, dy: cardMargin)
        let width = min(size.width, area.width)
        let height = min(size.height, area.height)
        let x = min(max((badge.midX - width / 2).rounded(), area.minX), area.maxX - width)
        let under = badge.maxY + cardGap
        let over = badge.minY - cardGap - height
        let y: CGFloat
        if under + height <= area.maxY {
            y = under
        } else if over >= area.minY {
            y = over
        } else {
            // No room on either side: the side that has more, as far as it goes.
            let roomUnder = area.maxY - under
            let roomOver = badge.minY - cardGap - area.minY
            y = min(max(roomUnder >= roomOver ? under : over, area.minY), area.maxY - height)
        }
        return CGRect(x: x, y: y.rounded(), width: width, height: height)
    }
}
