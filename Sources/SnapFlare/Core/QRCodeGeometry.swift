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

    /// The side of its badge that a card is on.
    enum CardSide: Equatable, Sendable {
        case under
        case over
    }

    /// Where a card is, and on which side of its badge.
    struct CardPlacement: Equatable, Sendable {
        let frame: CGRect
        let side: CardSide
    }

    /// How high a card can be on `side` of `badge`: from the gap to the margin of `bounds`, in
    /// whole points. Nothing when the badge is where there is no room on that side.
    static func cardRoom(on side: CardSide, badge: CGRect, within bounds: CGRect) -> CGFloat {
        let area = bounds.insetBy(dx: cardMargin, dy: cardMargin)
        let room =
            switch side {
            case .under: area.maxY - (badge.maxY + cardGap).rounded()
            case .over: (badge.minY - cardGap).rounded() - area.minY
            }
        return max(0, room)
    }

    /// Where the card of a badge is: under it, in the middle of it, as far as `bounds` allows; over
    /// it when there is no room under; and kept inside `bounds` at its sides. On whole points.
    ///
    /// A card has the side it was first put on for as long as it fits there. A card that is shown
    /// whole grows when it is unfolded, and a card that was over its badge, or under it, because
    /// the other side had no room, would jump to the other side when it grew, away from the
    /// pointer that is on it. So the card is told how much room its side has, and is as high as
    /// the room at most; it moves only when it does not fit on its side even so.
    ///
    /// - Parameters:
    ///   - badge: The badge it belongs to.
    ///   - bounds: What the card is kept in: the part of the view that can be seen.
    ///   - kept: The side it was on, if it was on one. It is tried first.
    ///   - size: What the card asks for when it can be `room` points high at most: its size when
    ///     it is folded does not depend on the room, and the size of one that is shown whole does.
    static func cardPlacement(
        badge: CGRect, within bounds: CGRect, keeping kept: CardSide? = nil,
        size: (_ room: CGFloat) -> CGSize
    ) -> CardPlacement {
        let area = bounds.insetBy(dx: cardMargin, dy: cardMargin)
        let first = kept ?? .under
        let second: CardSide = first == .under ? .over : .under

        func placement(_ side: CardSide, _ asked: CGSize, room: CGFloat) -> CardPlacement {
            let width = min(asked.width, area.width)
            let height = min(asked.height, room)
            let x = min(max((badge.midX - width / 2).rounded(), area.minX), area.maxX - width)
            let y =
                switch side {
                case .under: badge.maxY + cardGap
                case .over: badge.minY - cardGap - height
                }
            let frame = CGRect(x: x, y: y.rounded(), width: width, height: height)
            return CardPlacement(frame: frame, side: side)
        }

        for side in [first, second] {
            let room = cardRoom(on: side, badge: badge, within: bounds)
            let asked = size(room)
            if asked.height <= room { return placement(side, asked, room: room) }
        }
        // Neither side has the room it needs: the one that has more, which is the kept one when
        // they have as much, and the card is cut to it.
        let rooms = (
            first: cardRoom(on: first, badge: badge, within: bounds),
            second: cardRoom(on: second, badge: badge, within: bounds)
        )
        let side = rooms.first >= rooms.second ? first : second
        let room = side == first ? rooms.first : rooms.second
        return placement(side, size(room), room: room)
    }
}
