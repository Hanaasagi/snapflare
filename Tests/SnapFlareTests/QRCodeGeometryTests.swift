import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the badge of a QR code and its card go (F-019, M11.3).
@Suite("QRCodeGeometry")
struct QRCodeGeometryTests {
    // MARK: Badge size

    @Test(
        "a badge is a button of the bars wide, less on a small code, and never less than 20",
        arguments: [
            (CGSize(width: 200, height: 200), 28.0),
            (CGSize(width: 62, height: 62), 28.0),
            (CGSize(width: 60, height: 60), 27.0),
            (CGSize(width: 50, height: 50), 23.0),
            (CGSize(width: 44, height: 44), 20.0),
            (CGSize(width: 40, height: 40), 20.0),
            (CGSize(width: 10, height: 10), 20.0),
            (CGSize(width: 400, height: 50), 23.0),
            (CGSize(width: 50, height: 400), 23.0),
        ])
    func badgeSide(code: CGSize, expected: CGFloat) {
        #expect(QRCodeGeometry.badgeSide(forCode: code) == expected)
    }

    // MARK: Badge place

    private let visible = CGRect(x: 0, y: 0, width: 800, height: 600)

    @Test("a badge is in the middle of its code, on whole points")
    func badgeInTheMiddle() throws {
        let code = CGRect(x: 100, y: 100, width: 200, height: 200)

        let badge = try #require(QRCodeGeometry.badgeFrame(forCode: code, visible: visible))

        #expect(badge == CGRect(x: 186, y: 186, width: 28, height: 28))
    }

    @Test("a middle that falls between two points is put on one of them")
    func badgeOnWholePoints() throws {
        let code = CGRect(x: 100.25, y: 100.75, width: 201, height: 201)

        let badge = try #require(QRCodeGeometry.badgeFrame(forCode: code, visible: visible))

        #expect(badge.minX == badge.minX.rounded())
        #expect(badge.minY == badge.minY.rounded())
        #expect(abs(badge.midX - code.midX) <= 0.5)
        #expect(abs(badge.midY - code.midY) <= 0.5)
    }

    @Test("a badge on a code that is partly out of sight is in the middle of what can be seen")
    func badgeOnTheVisiblePart() throws {
        let code = CGRect(x: 700, y: 100, width: 200, height: 200)

        let badge = try #require(QRCodeGeometry.badgeFrame(forCode: code, visible: visible))

        #expect(badge == CGRect(x: 736, y: 186, width: 28, height: 28))
    }

    @Test("a badge is kept in the part that is seen, also when the code shows a sliver of itself")
    func badgeKeptInside() throws {
        let code = CGRect(x: -190, y: 100, width: 200, height: 200)

        let badge = try #require(QRCodeGeometry.badgeFrame(forCode: code, visible: visible))

        #expect(badge.minX == 0)
        #expect(visible.contains(badge))
    }

    @Test("a badge is kept in the part that is seen at its top, below and at its right too")
    func badgeKeptInsideAtTheOtherSides() throws {
        let top = CGRect(x: 100, y: -190, width: 200, height: 200)
        let right = CGRect(x: 790, y: 100, width: 200, height: 200)
        let bottom = CGRect(x: 100, y: 590, width: 200, height: 200)

        let high = try #require(QRCodeGeometry.badgeFrame(forCode: top, visible: visible))
        let far = try #require(QRCodeGeometry.badgeFrame(forCode: right, visible: visible))
        let low = try #require(QRCodeGeometry.badgeFrame(forCode: bottom, visible: visible))

        #expect(high.minY == 0)
        #expect(far.maxX == 800)
        #expect(low.maxY == 600)
        for badge in [high, far, low] { #expect(visible.contains(badge)) }
    }

    @Test("a part that is seen smaller than a badge gets a badge as small as it")
    func badgeInASmallPart() throws {
        let small = CGRect(x: 0, y: 0, width: 20, height: 24)

        let badge = try #require(
            QRCodeGeometry.badgeFrame(
                forCode: CGRect(x: -50, y: -50, width: 300, height: 300), visible: small))

        #expect(badge.width == 20)
        #expect(small.contains(badge))
    }

    @Test("the part that is seen need not start at zero")
    func badgeInAPartWithAnOrigin() throws {
        let part = CGRect(x: 100, y: 50, width: 300, height: 200)
        let code = CGRect(x: 150, y: 80, width: 100, height: 100)

        let badge = try #require(QRCodeGeometry.badgeFrame(forCode: code, visible: part))

        #expect(badge == CGRect(x: 186, y: 116, width: 28, height: 28))
    }

    @Test("a code that cannot be seen has no badge, also when it touches the edge")
    func badgeOnACodeOutOfSight() {
        #expect(
            QRCodeGeometry.badgeFrame(
                forCode: CGRect(x: 900, y: 100, width: 50, height: 50), visible: visible) == nil)
        #expect(
            QRCodeGeometry.badgeFrame(
                forCode: CGRect(x: 800, y: 100, width: 50, height: 50), visible: visible) == nil)
        #expect(
            QRCodeGeometry.badgeFrame(
                forCode: CGRect(x: 100, y: -50, width: 50, height: 50), visible: visible) == nil)
        #expect(
            QRCodeGeometry.badgeFrame(
                forCode: CGRect(x: 100, y: 100, width: 50, height: 50), visible: .zero) == nil)
    }

    // MARK: Outline

    @Test("the outline is the code and a little more all round")
    func outline() {
        let outline = QRCodeGeometry.outlineFrame(
            forCode: CGRect(x: 10, y: 20, width: 100, height: 50))

        #expect(outline == CGRect(x: 6, y: 16, width: 108, height: 58))
    }

    // MARK: What is kept

    @Test("a code in the part that is kept is kept, one that is cut by its edge is not")
    func isKept() {
        let region = CGRect(x: 0, y: 0, width: 100, height: 100)

        #expect(QRCodeGeometry.isKept(CGRect(x: 10, y: 10, width: 50, height: 50), in: region))
        #expect(QRCodeGeometry.isKept(CGRect(x: 0, y: 0, width: 100, height: 100), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: 60, y: 60, width: 50, height: 50), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: -20, y: 10, width: 50, height: 50), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: 10, y: -20, width: 50, height: 50), in: region))
    }

    @Test("a code may stick out by a point, since the detector and the pixels do not agree to it")
    func keptToleranceIsAPoint() {
        let region = CGRect(x: 0, y: 0, width: 100, height: 100)

        #expect(QRCodeGeometry.isKept(CGRect(x: -1, y: 0, width: 50, height: 50), in: region))
        #expect(QRCodeGeometry.isKept(CGRect(x: 60, y: 60, width: 41, height: 41), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: -1.5, y: 0, width: 50, height: 50), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: 60, y: 60, width: 42, height: 41), in: region))
        #expect(!QRCodeGeometry.isKept(CGRect(x: 60, y: 60, width: 41, height: 42), in: region))
    }

    // MARK: Card

    private let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
    private let card = CGSize(width: 300, height: 100)

    /// A card that is as large as `size` however much room it is offered: a folded one.
    private func fixed(_ size: CGSize) -> (CGFloat) -> CGSize {
        { _ in size }
    }

    /// A card that takes the room it is offered, up to `most`: one that is shown whole and
    /// scrolls.
    private func filling(width: CGFloat = 300, most: CGFloat) -> (CGFloat) -> CGSize {
        { room in CGSize(width: width, height: min(most, room)) }
    }

    private func place(
        _ badge: CGRect, size: CGSize? = nil, within area: CGRect? = nil,
        keeping side: QRCodeGeometry.CardSide? = nil
    ) -> QRCodeGeometry.CardPlacement {
        QRCodeGeometry.cardPlacement(
            badge: badge, within: area ?? bounds, keeping: side, size: fixed(size ?? card))
    }

    @Test("a card is under its badge, in the middle of it, eight points away")
    func cardUnder() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let placement = place(badge)

        #expect(placement.frame == CGRect(x: 250, y: 322, width: 300, height: 100))
        #expect(placement.side == .under)
    }

    @Test("a card is over its badge when there is no room under it")
    func cardOver() {
        let badge = CGRect(x: 386, y: 500, width: 28, height: 28)

        let placement = place(badge)

        #expect(placement.frame == CGRect(x: 250, y: 392, width: 300, height: 100))
        #expect(placement.side == .over)
    }

    @Test("a card is under when it just fits under, and over when it is a point too large")
    func cardEdge() {
        // The area ends at 592: a card of 100 under a badge that ends at 484 + 8 fits to 592.
        let fits = CGRect(x: 386, y: 456, width: 28, height: 28)
        let over = CGRect(x: 386, y: 457, width: 28, height: 28)

        #expect(place(fits).frame.minY == 492)
        #expect(place(fits).side == .under)
        #expect(place(over).frame.minY == 349)
        #expect(place(over).side == .over)
    }

    @Test("a card is kept in the bounds at its sides, with a margin")
    func cardKeptAtTheSides() {
        let left = CGRect(x: 0, y: 100, width: 28, height: 28)
        let right = CGRect(x: 772, y: 100, width: 28, height: 28)

        #expect(place(left).frame.minX == 8)
        #expect(place(right).frame.maxX == 792)
    }

    @Test("a card is on whole points")
    func cardOnWholePoints() {
        let badge = CGRect(x: 386.25, y: 286.25, width: 28, height: 28)

        let frame = place(badge, size: CGSize(width: 301, height: 99.5)).frame

        #expect(frame.minX == 250)
        #expect(frame.minY == 322)
    }

    @Test("a card that is wider than the bounds is cut to them, less the margin")
    func cardWiderThanTheBounds() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let frame = place(badge, size: CGSize(width: 2_000, height: 100)).frame

        #expect(frame == CGRect(x: 8, y: 322, width: 784, height: 100))
    }

    @Test("the bounds may have an origin")
    func cardInBoundsWithAnOrigin() {
        let part = CGRect(x: 100, y: 50, width: 600, height: 400)
        let badge = CGRect(x: 380, y: 100, width: 28, height: 28)

        let frame = place(badge, within: part).frame

        #expect(frame == CGRect(x: 244, y: 136, width: 300, height: 100))
    }

    @Test("wherever the badge is, the card is in the bounds and does not cover the badge")
    func cardEverywhere() {
        for x in stride(from: 0.0, through: 772.0, by: 43.0) {
            for y in stride(from: 0.0, through: 572.0, by: 37.0) {
                let badge = CGRect(x: x, y: y, width: 28, height: 28)

                let frame = place(badge).frame

                #expect(bounds.insetBy(dx: 8, dy: 8).contains(frame), "badge at \(x), \(y)")
                #expect(!frame.intersects(badge), "badge at \(x), \(y)")
                #expect(frame.size == card)
            }
        }
    }

    // MARK: Room

    @Test("the room of a side is what is left from the gap to the margin of the bounds")
    func room() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)
        let low = CGRect(x: 386, y: 560, width: 28, height: 28)

        // Under: from 286 + 28 + 8 to 592. Over: from 8 to 286 - 8.
        #expect(QRCodeGeometry.cardRoom(on: .under, badge: badge, within: bounds) == 270)
        #expect(QRCodeGeometry.cardRoom(on: .over, badge: badge, within: bounds) == 270)
        #expect(QRCodeGeometry.cardRoom(on: .under, badge: low, within: bounds) == 0)
        #expect(QRCodeGeometry.cardRoom(on: .over, badge: low, within: bounds) == 544)
    }

    @Test("a side that has no room has none, it does not have less than none")
    func roomIsNeverBelowZero() {
        let top = CGRect(x: 386, y: 0, width: 28, height: 28)

        #expect(QRCodeGeometry.cardRoom(on: .over, badge: top, within: bounds) == 0)
    }

    // MARK: A card that grows

    @Test("a card is told how much room its side has, and is as high as it is, when it fits")
    func cardIsToldTheRoom() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)
        var told: [CGFloat] = []

        let placement = QRCodeGeometry.cardPlacement(
            badge: badge, within: bounds, keeping: nil,
            size: { room in
                told.append(room)
                return CGSize(width: 300, height: 150)
            })

        #expect(told == [270])
        #expect(placement.frame.height == 150)
    }

    @Test("a card that takes all the room it is given is as high as the room, and keeps its side")
    func cardThatFillsTheRoom() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let placement = QRCodeGeometry.cardPlacement(
            badge: badge, within: bounds, keeping: nil, size: filling(most: 400))

        #expect(placement.side == .under)
        #expect(placement.frame == CGRect(x: 250, y: 322, width: 300, height: 270))
        #expect(placement.frame.maxY == 592, "as far as the area goes, and not past it")
    }

    @Test("a card that grows stays on its side: it does not jump to the other one")
    func growingKeepsTheSide() {
        // Under it there is room for 270, over it for 270 too; a card of 100 and one of 250 are
        // both under it, as they were when the card was a short one.
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let folded = place(badge, size: CGSize(width: 300, height: 60))
        let grown = place(badge, size: CGSize(width: 300, height: 250), keeping: folded.side)

        #expect(folded.side == .under)
        #expect(grown.side == .under)
        #expect(grown.frame.minY == folded.frame.minY, "the top edge of the card did not move")
    }

    @Test("a card that was put over its badge is kept there when it fits under it too")
    func keepsTheSideItWasPutOn() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let placement = place(badge, keeping: .over)

        #expect(placement.side == .over)
        #expect(placement.frame.maxY == badge.minY - 8)
    }

    @Test("a card that no longer fits where it was is put on the other side")
    func movesWhenItNoLongerFits() {
        // The badge is where under it there are 56 points, and the card asks for 100.
        let badge = CGRect(x: 386, y: 500, width: 28, height: 28)

        let placement = place(badge, keeping: .under)

        #expect(placement.side == .over)
        #expect(placement.frame.maxY == badge.minY - 8)
    }

    @Test("a card that fits as it is on the other side goes there, and is not cut to a larger room")
    func fitsWholeOnTheSideThatHasLess() {
        // Under the badge there are 456 points and over it 84. With 456 the card asks for 500,
        // which it does not have; with 84 it asks for 60, which it does.
        let badge = CGRect(x: 386, y: 100, width: 28, height: 28)
        let asks: (CGFloat) -> CGSize = { room in CGSize(width: 300, height: room >= 400 ? 500 : 60)
        }

        let placement = QRCodeGeometry.cardPlacement(
            badge: badge, within: bounds, keeping: .under, size: asks)

        #expect(QRCodeGeometry.cardRoom(on: .under, badge: badge, within: bounds) == 456)
        #expect(QRCodeGeometry.cardRoom(on: .over, badge: badge, within: bounds) == 84)
        #expect(placement.side == .over)
        #expect(placement.frame == CGRect(x: 250, y: 32, width: 300, height: 60))
    }

    @Test("the kept side is asked first, and the other one only if the card does not fit there")
    func asksTheKeptSideFirst() {
        let low = CGRect(x: 386, y: 500, width: 28, height: 28)
        var told: [CGFloat] = []
        let ask: (CGFloat) -> CGSize = { room in
            told.append(room)
            return CGSize(width: 300, height: 100)
        }

        _ = QRCodeGeometry.cardPlacement(badge: low, within: bounds, keeping: .over, size: ask)
        #expect(told == [484])

        told = []
        _ = QRCodeGeometry.cardPlacement(badge: low, within: bounds, keeping: nil, size: ask)
        #expect(told == [56, 484], "under, which is where a card goes first, then over")
    }

    @Test("a card that fits on neither side goes to the side that has more, cut to its room")
    func cardWithNoRoom() {
        let small = CGRect(x: 0, y: 0, width: 400, height: 300)
        let tall = CGSize(width: 200, height: 250)
        let low = CGRect(x: 186, y: 200, width: 28, height: 28)
        let high = CGRect(x: 186, y: 40, width: 28, height: 28)

        let nearTheBottom = place(low, size: tall, within: small)
        let nearTheTop = place(high, size: tall, within: small)

        // The badge is low, the room is above it: the card goes up to the top of the area.
        #expect(nearTheBottom.side == .over)
        #expect(nearTheBottom.frame == CGRect(x: 100, y: 8, width: 200, height: 184))
        // The badge is high, the room is under it: the card goes down to the bottom of the area.
        #expect(nearTheTop.side == .under)
        #expect(nearTheTop.frame == CGRect(x: 100, y: 76, width: 200, height: 216))
        // Neither card is over its badge.
        #expect(!nearTheBottom.frame.intersects(low))
        #expect(!nearTheTop.frame.intersects(high))
    }

    @Test("a card that fits on neither side, and has as much room on both, stays where it was")
    func noRoomKeepsTheSideOnATie() {
        let small = CGRect(x: 0, y: 0, width: 400, height: 300)
        let tall = CGSize(width: 200, height: 250)
        // Under: from 136 + 28 + 8 to 292. Over: from 8 to 136 - 8. A hundred and twenty each.
        let middle = CGRect(x: 186, y: 136, width: 28, height: 28)

        #expect(QRCodeGeometry.cardRoom(on: .under, badge: middle, within: small) == 120)
        #expect(QRCodeGeometry.cardRoom(on: .over, badge: middle, within: small) == 120)
        #expect(place(middle, size: tall, within: small, keeping: .over).side == .over)
        #expect(place(middle, size: tall, within: small, keeping: .under).side == .under)
        #expect(place(middle, size: tall, within: small).side == .under)
    }
}
