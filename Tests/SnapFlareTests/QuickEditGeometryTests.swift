import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the mouse is on a selection that is edited in place, and where the bar of tools goes
/// (M10.5, F-014), on rectangles in the points of a display with the origin at its top left.
@Suite("QuickEditGeometry")
struct QuickEditGeometryTests {
    /// The display of the development machine: 1470 × 956 points, 923 of them usable: the menu
    /// bar is 33 points high at the top, and the Dock is hidden.
    private let display = CGRect(x: 0, y: 0, width: 1470, height: 956)
    private let visible = CGRect(x: 0, y: 33, width: 1470, height: 923)
    /// A bar of the tools: wide, and 40 points high.
    private let bar = CGSize(width: 480, height: 40)
    private let selection = CGRect(x: 300, y: 200, width: 600, height: 400)

    // MARK: What the mouse is on

    @Test("a corner is taken in a square that reaches further outside the selection than inside it")
    func corners() {
        let corners: [(AnnotationHandle, CGPoint, CGFloat, CGFloat)] = [
            (.topLeft, CGPoint(x: 300, y: 200), 1, 1),
            (.topRight, CGPoint(x: 900, y: 200), -1, 1),
            (.bottomRight, CGPoint(x: 900, y: 600), -1, -1),
            (.bottomLeft, CGPoint(x: 300, y: 600), 1, -1),
        ]
        for (handle, corner, ex, ey) in corners {
            // `ex` and `ey` point into the selection: 8 points of the square are in it, 16 are
            // out of it.
            let inner = CGPoint(x: corner.x + ex * 8, y: corner.y + ey * 8)
            let outer = CGPoint(x: corner.x - ex * 16, y: corner.y - ey * 16)
            #expect(
                QuickEditGeometry.target(at: inner, of: selection) == .handle(handle), "\(handle)")
            #expect(
                QuickEditGeometry.target(at: outer, of: selection) == .handle(handle), "\(handle)")
            // A point further out, or further in, is not in the square.
            let beyond = CGPoint(x: corner.x - ex * 17, y: corner.y - ey * 17)
            #expect(QuickEditGeometry.target(at: beyond, of: selection) == .outside, "\(handle)")
            let deeper = CGPoint(x: corner.x + ex * 9, y: corner.y + ey * 9)
            #expect(QuickEditGeometry.target(at: deeper, of: selection) == .inside, "\(handle)")
        }
    }

    @Test("an edge is taken in a band along it, 10 points outside it and 4 inside it")
    func edges() {
        // Far from every corner: a quarter of the way along each edge.
        let cases: [(CGPoint, AnnotationHandle)] = [
            (CGPoint(x: 300 - 10, y: 300), .left),
            (CGPoint(x: 300 + 4, y: 300), .left),
            (CGPoint(x: 900 - 4, y: 300), .right),
            (CGPoint(x: 900 + 10, y: 300), .right),
            (CGPoint(x: 450, y: 200 - 10), .top),
            (CGPoint(x: 450, y: 200 + 4), .top),
            (CGPoint(x: 450, y: 600 - 4), .bottom),
            (CGPoint(x: 450, y: 600 + 10), .bottom),
        ]
        for (point, handle) in cases {
            #expect(
                QuickEditGeometry.target(at: point, of: selection) == .handle(handle), "\(point)")
        }
    }

    @Test("a point just beyond the band of an edge is inside or outside, as it is")
    func justBeyondTheBand() {
        #expect(QuickEditGeometry.target(at: CGPoint(x: 305, y: 400), of: selection) == .inside)
        #expect(QuickEditGeometry.target(at: CGPoint(x: 289, y: 400), of: selection) == .outside)
        #expect(QuickEditGeometry.target(at: CGPoint(x: 600, y: 189), of: selection) == .outside)
        #expect(QuickEditGeometry.target(at: CGPoint(x: 600, y: 611), of: selection) == .outside)
    }

    @Test("inside is the selection that is not a corner or an edge, outside is everything else")
    func insideAndOutside() {
        #expect(QuickEditGeometry.target(at: CGPoint(x: 600, y: 400), of: selection) == .inside)
        #expect(QuickEditGeometry.target(at: CGPoint(x: 100, y: 100), of: selection) == .outside)
    }

    @Test("a corner wins where it and an edge are both in reach")
    func cornerBeforeEdge() {
        // 6 points above the top left corner and level with the left edge: the top and the left
        // band both have it, and so does the square of the corner.
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 300, y: 194), of: selection)
                == .handle(.topLeft))
    }

    @Test("with no hold on the corners and the edges, a point is only inside or outside")
    func noHold() {
        // Where a corner and an edge of the selection would take it, and the place out of it.
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 303, y: 203), of: selection, takesHold: false)
                == .inside)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 290, y: 190), of: selection, takesHold: false)
                == .outside)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 302, y: 400), of: selection, takesHold: false)
                == .inside)
    }

    @Test("a small selection has smaller places, so that its corners and edges do not cover it")
    func smallSelection() {
        // 30 × 30: the square of a corner is 10 wide, 3.3 of it inside and 6.7 outside.
        let small = CGRect(x: 500, y: 500, width: 30, height: 30)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 494, y: 494), of: small) == .handle(.topLeft))
        #expect(QuickEditGeometry.target(at: CGPoint(x: 492, y: 492), of: small) == .outside)
        // Its middle is its own.
        #expect(QuickEditGeometry.target(at: CGPoint(x: 515, y: 515), of: small) == .inside)
    }

    @Test("a point is held inside the selection, its edges included")
    func clampingAPoint() {
        let region = CGRect(x: 10, y: 20, width: 100, height: 50)

        #expect(
            QuickEditGeometry.clamped(CGPoint(x: -5, y: 500), to: region) == CGPoint(x: 10, y: 70))
        #expect(
            QuickEditGeometry.clamped(CGPoint(x: 111, y: 19), to: region) == CGPoint(x: 110, y: 20))
        #expect(
            QuickEditGeometry.clamped(CGPoint(x: 50, y: 40), to: region) == CGPoint(x: 50, y: 40))
    }

    // MARK: The bar

    @Test("the bar is under the selection with its right edge on the selection's, 12 points away")
    func barBelow() {
        let placement = QuickEditGeometry.placeBar(size: bar, for: selection, within: visible)

        #expect(placement.side == .below)
        #expect(placement.frame == CGRect(x: 420, y: 612, width: 480, height: 40))
    }

    @Test("the bar fits under the selection exactly when its lower edge is 8 points inside")
    func barBelowAtTheLimit() {
        // The lowest the bar can be: 956 − 8 − 40 = 908, so the selection ends at 908 − 12 = 896.
        let atTheLimit = CGRect(x: 300, y: 500, width: 600, height: 396)
        let justPast = CGRect(x: 300, y: 500, width: 600, height: 397)

        #expect(
            QuickEditGeometry.placeBar(size: bar, for: atTheLimit, within: visible).side == .below)
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: justPast, within: visible).side == .above)
    }

    @Test("a selection so near the top that its label is under it has the bar under the label")
    func barUnderTheLabel() {
        // The label goes above the selection when it has 32 points to go in, and under it when it
        // has not.
        let noRoomAbove = CGRect(x: 300, y: 31, width: 600, height: 300)
        let roomAbove = CGRect(x: 300, y: 32, width: 600, height: 300)

        let under = QuickEditGeometry.placeBar(size: bar, for: noRoomAbove, within: visible)
        let beside = QuickEditGeometry.placeBar(size: bar, for: roomAbove, within: visible)

        #expect(under.side == .below)
        // 31 + 300 + 12 + 32
        #expect(under.frame.minY == 375)
        // 32 + 300 + 12
        #expect(beside.frame.minY == 344)
    }

    @Test("with no room under it the bar is above the selection, above its size label")
    func barAbove() {
        let low = CGRect(x: 300, y: 500, width: 600, height: 440)

        let placement = QuickEditGeometry.placeBar(size: bar, for: low, within: visible)

        #expect(placement.side == .above)
        // 500 − 12 − 32 − 40
        #expect(placement.frame == CGRect(x: 420, y: 416, width: 480, height: 40))
    }

    @Test("the bar fits above exactly when its upper edge is 8 points inside the visible area")
    func barAboveAtTheLimit() {
        // The highest: 33 + 8 = 41, so the selection has to start at 41 + 40 + 32 + 12 = 125.
        let fits = CGRect(x: 300, y: 125, width: 600, height: 822)
        let tooHigh = CGRect(x: 300, y: 124, width: 600, height: 823)

        #expect(QuickEditGeometry.placeBar(size: bar, for: fits, within: visible).side == .above)
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: tooHigh, within: visible).side == .inside)
    }

    @Test("a selection that is the whole display has the bar inside, in the middle, near its foot")
    func barInside() {
        let placement = QuickEditGeometry.placeBar(size: bar, for: display, within: visible)

        #expect(placement.side == .inside)
        // 12 above the lower edge of the selection, 956 − 12 − 40 = 904, which is above the 908
        // that the visible area allows at the most.
        #expect(placement.frame == CGRect(x: 495, y: 904, width: 480, height: 40))
    }

    @Test("inside a selection that nearly fills the display the bar is 12 above its lower edge")
    func barInsideANearlyWholeSelection() {
        let nearlyWhole = CGRect(x: 100, y: 40, width: 1200, height: 900)

        let placement = QuickEditGeometry.placeBar(size: bar, for: nearlyWhole, within: visible)

        #expect(placement.side == .inside)
        // The selection ends 940 down: 940 − 12 − 40, which the visible area lets be. The middle
        // of the selection is at 700.
        #expect(placement.frame == CGRect(x: 460, y: 888, width: 480, height: 40))
    }

    @Test("with a Dock the bar inside keeps above it")
    func barInsideAboveTheDock() {
        let withDock = CGRect(x: 0, y: 33, width: 1470, height: 923 - 80)

        let placement = QuickEditGeometry.placeBar(size: bar, for: display, within: withDock)

        #expect(placement.side == .inside)
        #expect(placement.frame.maxY == withDock.maxY - QuickEditGeometry.barMargin)
        #expect(placement.frame.midX == display.midX)
    }

    @Test("sideways the bar stays inside the visible area, and the left end wins when it is wide")
    func barSideways() {
        let nearTheLeft = CGRect(x: 20, y: 200, width: 100, height: 100)
        let nearTheRight = CGRect(x: 1400, y: 200, width: 68, height: 100)

        // Right edge at 120, so the left would be −360: held at 8.
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: nearTheLeft, within: visible).frame.minX == 8
        )
        // Right edge at 1468: the bar would end 6 past the 1462 that is allowed.
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: nearTheRight, within: visible).frame.maxX
                == 1462)
        // A visible area narrower than the bar: the left end is at the margin.
        let narrow = CGRect(x: 0, y: 33, width: 300, height: 900)
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: nearTheLeft, within: narrow).frame.minX == 8)
    }

    @Test("a visible area that does not start at the origin is counted from where it starts")
    func barInAShiftedArea() {
        let shifted = CGRect(x: 100, y: 50, width: 800, height: 600)
        let region = CGRect(x: 150, y: 100, width: 300, height: 200)

        let placement = QuickEditGeometry.placeBar(size: bar, for: region, within: shifted)

        #expect(placement.side == .below)
        // Right edge 450, so the bar is at −30: held at 100 + 8.
        #expect(placement.frame.minX == 108)
        #expect(placement.frame.minY == 312)
    }

    @Test("the place the user dragged the bar to is its place, held inside the visible area")
    func barMoved() {
        let anywhere = QuickEditGeometry.placeBar(
            size: bar, for: selection, within: visible, moved: CGPoint(x: 50, y: 70))
        #expect(anywhere.side == .moved)
        #expect(anywhere.frame == CGRect(x: 50, y: 70, width: 480, height: 40))

        let toTheCorner = QuickEditGeometry.placeBar(
            size: bar, for: selection, within: visible, moved: CGPoint(x: 5_000, y: 5_000))
        #expect(toTheCorner.frame == CGRect(x: 982, y: 908, width: 480, height: 40))

        let beyondTheTopLeft = QuickEditGeometry.placeBar(
            size: bar, for: selection, within: visible, moved: CGPoint(x: -100, y: -100))
        #expect(beyondTheTopLeft.frame == CGRect(x: 8, y: 41, width: 480, height: 40))
    }

    @Test("the place the user chose does not depend on the selection")
    func movedBarIgnoresTheSelection() {
        let moved = CGPoint(x: 200, y: 300)

        let one = QuickEditGeometry.placeBar(
            size: bar, for: selection, within: visible, moved: moved)
        let another = QuickEditGeometry.placeBar(
            size: bar, for: display, within: visible, moved: moved)

        #expect(one == another)
    }

    // MARK: The card

    /// A selection of 400 by 300 points, and cards of 260 by 47 to put by it. All the points
    /// count the same way; which way does not matter to the rule.
    private let chosen = CGRect(x: 100, y: 100, width: 400, height: 300)

    private func card(
        _ edge: AttributeLayerGeometry.Edge, x: CGFloat = 150, y: CGFloat
    ) -> AttributeLayerGeometry.Placement {
        AttributeLayerGeometry.Placement(
            frame: CGRect(x: x, y: y, width: 260, height: 47), caretX: 20, edge: edge)
    }

    @Test("the card goes under the bar when it has room there and does not cover the selection")
    func cardUnderTheBar() {
        let under = card(.below, y: 450)
        let overTheSelection = card(.above, y: 330)
        let clear = card(.above, y: 20)

        #expect(
            QuickEditGeometry.cardPlacement(
                below: under, above: overTheSelection, selection: chosen) == under)
        // Nothing in the way on either side: under, where a card goes by what it belongs to.
        #expect(
            QuickEditGeometry.cardPlacement(below: under, above: clear, selection: chosen) == under)
    }

    @Test("it goes above the bar when under it would cover the selection and above would not")
    func cardAboveToKeepTheSelectionInView() {
        let over = card(.below, y: 380)
        let clear = card(.above, y: 20)

        #expect(
            QuickEditGeometry.cardPlacement(below: over, above: clear, selection: chosen) == clear)
    }

    @Test("it is under the bar when the selection would be covered on either side")
    func cardUnderWhenBothCover() {
        let under = card(.below, y: 380)
        let above = card(.above, y: 330)

        #expect(
            QuickEditGeometry.cardPlacement(below: under, above: above, selection: chosen) == under)
    }

    @Test("with room on one side only, the card is on that side, whatever it covers")
    func cardOnTheOneSideThatHasRoom() {
        let onlyAbove = card(.above, y: 330)
        let onlyBelow = card(.below, y: 380)

        // Asked for the side under, the geometry says above: the one that fits. The same for the
        // other way round. In both the card covers the selection, and has nowhere else to go.
        #expect(
            QuickEditGeometry.cardPlacement(
                below: onlyAbove, above: onlyAbove, selection: chosen) == onlyAbove)
        #expect(
            QuickEditGeometry.cardPlacement(
                below: onlyBelow, above: onlyBelow, selection: chosen) == onlyBelow)
    }

    @Test("a card that only touches the selection does not cover it, one that is a point in does")
    func touchingIsNotCovering() {
        let touchingBelow = card(.below, y: chosen.maxY)
        let touchingAbove = card(.above, y: chosen.minY - 47)
        let aPointIn = card(.below, y: chosen.maxY - 1)

        // The card under the bar touches the selection and is not in the way of it.
        #expect(
            QuickEditGeometry.cardPlacement(
                below: touchingBelow, above: touchingAbove, selection: chosen) == touchingBelow)
        // The same card a point further up is in the way, and the one above, that only touches
        // it, is not.
        #expect(
            QuickEditGeometry.cardPlacement(
                below: aPointIn, above: touchingAbove, selection: chosen) == touchingAbove)
    }

    @Test("a card that is beside the selection does not cover it, however near")
    func besideIsNotCovering() {
        // 100 + 400 = 500 is the right edge of the selection: a card from 500 on is beside it.
        let beside = card(.below, x: 500, y: 200)
        let above = card(.above, y: 20)

        #expect(
            QuickEditGeometry.cardPlacement(below: beside, above: above, selection: chosen)
                == beside)
    }

    // MARK: Coordinates

    @Test("flipping a rectangle in a view of 956 points turns the y axis over, and back again")
    func flipping() {
        let rect = CGRect(x: 10, y: 20, width: 30, height: 40)

        let flipped = QuickEditGeometry.flipped(rect, in: 956)

        #expect(flipped == CGRect(x: 10, y: 896, width: 30, height: 40))
        #expect(QuickEditGeometry.flipped(flipped, in: 956) == rect)
        #expect(
            QuickEditGeometry.flipped(CGPoint(x: 5, y: 6), in: 956) == CGPoint(x: 5, y: 950))
    }
}
