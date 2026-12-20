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

    @Test("a card is under its badge, in the middle of it, eight points away")
    func cardUnder() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let frame = QRCodeGeometry.cardFrame(size: card, badge: badge, within: bounds)

        #expect(frame == CGRect(x: 250, y: 322, width: 300, height: 100))
    }

    @Test("a card is over its badge when there is no room under it")
    func cardOver() {
        let badge = CGRect(x: 386, y: 500, width: 28, height: 28)

        let frame = QRCodeGeometry.cardFrame(size: card, badge: badge, within: bounds)

        #expect(frame == CGRect(x: 250, y: 392, width: 300, height: 100))
    }

    @Test("a card is under when it just fits under, and over when it is a point too large")
    func cardEdge() {
        // The area ends at 592: a card of 100 under a badge that ends at 484 + 8 fits to 592.
        let fits = CGRect(x: 386, y: 456, width: 28, height: 28)
        let over = CGRect(x: 386, y: 457, width: 28, height: 28)

        #expect(QRCodeGeometry.cardFrame(size: card, badge: fits, within: bounds).minY == 492)
        #expect(QRCodeGeometry.cardFrame(size: card, badge: over, within: bounds).minY == 349)
    }

    @Test("a card is kept in the bounds at its sides, with a margin")
    func cardKeptAtTheSides() {
        let left = CGRect(x: 0, y: 100, width: 28, height: 28)
        let right = CGRect(x: 772, y: 100, width: 28, height: 28)

        #expect(QRCodeGeometry.cardFrame(size: card, badge: left, within: bounds).minX == 8)
        #expect(QRCodeGeometry.cardFrame(size: card, badge: right, within: bounds).maxX == 792)
    }

    @Test("a card is on whole points")
    func cardOnWholePoints() {
        let badge = CGRect(x: 386.25, y: 286.25, width: 28, height: 28)

        let frame = QRCodeGeometry.cardFrame(
            size: CGSize(width: 301, height: 99.5), badge: badge, within: bounds)

        #expect(frame.minX == 250)
        #expect(frame.minY == 322)
    }

    @Test("a card that is larger than the bounds is cut to the bounds, less the margin")
    func cardLargerThanTheBounds() {
        let badge = CGRect(x: 386, y: 286, width: 28, height: 28)

        let frame = QRCodeGeometry.cardFrame(
            size: CGSize(width: 2_000, height: 2_000), badge: badge, within: bounds)

        #expect(frame == CGRect(x: 8, y: 8, width: 784, height: 584))
    }

    @Test("the bounds may have an origin")
    func cardInBoundsWithAnOrigin() {
        let part = CGRect(x: 100, y: 50, width: 600, height: 400)
        let badge = CGRect(x: 380, y: 100, width: 28, height: 28)

        let frame = QRCodeGeometry.cardFrame(size: card, badge: badge, within: part)

        #expect(frame == CGRect(x: 244, y: 136, width: 300, height: 100))
    }

    @Test("wherever the badge is, the card is in the bounds and does not cover the badge")
    func cardEverywhere() {
        for x in stride(from: 0.0, through: 772.0, by: 43.0) {
            for y in stride(from: 0.0, through: 572.0, by: 37.0) {
                let badge = CGRect(x: x, y: y, width: 28, height: 28)

                let frame = QRCodeGeometry.cardFrame(size: card, badge: badge, within: bounds)

                #expect(bounds.insetBy(dx: 8, dy: 8).contains(frame), "badge at \(x), \(y)")
                #expect(!frame.intersects(badge), "badge at \(x), \(y)")
                #expect(frame.size == card)
            }
        }
    }

    @Test(
        "when it fits neither under nor over, the card is kept in the bounds, on the roomier side")
    func cardWithNoRoom() {
        let small = CGRect(x: 0, y: 0, width: 400, height: 300)
        let tall = CGSize(width: 200, height: 250)
        let low = CGRect(x: 186, y: 200, width: 28, height: 28)
        let high = CGRect(x: 186, y: 40, width: 28, height: 28)

        let nearTheBottom = QRCodeGeometry.cardFrame(size: tall, badge: low, within: small)
        let nearTheTop = QRCodeGeometry.cardFrame(size: tall, badge: high, within: small)

        #expect(small.insetBy(dx: 8, dy: 8).contains(nearTheBottom))
        #expect(small.insetBy(dx: 8, dy: 8).contains(nearTheTop))
        // The badge is low, the room is above it: the card goes up to the top of the area.
        #expect(nearTheBottom.minY == 8)
        // The badge is high, the room is under it: the card goes down to the bottom of the area.
        #expect(nearTheTop.maxY == 292)
    }
}
