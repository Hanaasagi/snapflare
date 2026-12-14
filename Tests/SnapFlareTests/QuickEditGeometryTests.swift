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

    @Test("a handle that is in reach is the target, the corners and the middles of the edges")
    func handles() {
        for (handle, position) in CropGeometry.handlePositions(of: selection) {
            let point = CGPoint(x: position.x + 2, y: position.y + 2)
            #expect(
                QuickEditGeometry.target(at: point, of: selection, handleReach: 7)
                    == .handle(handle),
                "\(handle)")
        }
    }

    @Test("inside is the selection that is not a handle or an edge, outside is everything else")
    func insideAndOutside() {
        let inside = CGPoint(x: 600, y: 400)
        let outside = CGPoint(x: 100, y: 100)

        #expect(QuickEditGeometry.target(at: inside, of: selection, handleReach: 7) == .inside)
        #expect(QuickEditGeometry.target(at: outside, of: selection, handleReach: 7) == .outside)
    }

    @Test("an edge is taken hold of anywhere along it, within 4 points on either side")
    func edges() {
        // Far from every handle: a quarter of the way along each edge.
        let cases: [(CGPoint, AnnotationHandle)] = [
            (CGPoint(x: 300 - 4, y: 300), .left),
            (CGPoint(x: 300 + 4, y: 300), .left),
            (CGPoint(x: 900 - 4, y: 300), .right),
            (CGPoint(x: 900 + 4, y: 300), .right),
            (CGPoint(x: 450, y: 200 - 4), .top),
            (CGPoint(x: 450, y: 200 + 4), .top),
            (CGPoint(x: 450, y: 600 - 4), .bottom),
            (CGPoint(x: 450, y: 600 + 4), .bottom),
        ]
        for (point, handle) in cases {
            #expect(
                QuickEditGeometry.target(at: point, of: selection, handleReach: 7)
                    == .handle(handle),
                "\(point)")
        }
    }

    @Test("five points from an edge is not on it: inside or outside, as it is")
    func justBeyondTheReach() {
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 305, y: 300), of: selection, handleReach: 7)
                == .inside)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 295, y: 300), of: selection, handleReach: 7)
                == .outside)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 450, y: 195), of: selection, handleReach: 7)
                == .outside)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 450, y: 605), of: selection, handleReach: 7)
                == .outside)
    }

    @Test("the reach of an edge ends where the edge does, a little beyond its corners")
    func edgeAlongItsLength() {
        // Above the top left corner by 5, and level with the left edge: the corner handle (7)
        // takes it, and a point 10 above is outside, beyond the reach of the edge's end.
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 300, y: 195), of: selection, handleReach: 7)
                == .handle(.topLeft))
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 300, y: 190), of: selection, handleReach: 7)
                == .outside)
        // A reach of 0 for the handles leaves the edges alone: the end of the left edge, 4
        // points above the corner, is still on it.
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 300, y: 196), of: selection) == .left)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 300, y: 195), of: selection) == nil)
    }

    @Test("the top and the bottom edge are taken hold of a little beyond their ends too")
    func edgeBeyondItsEnds() {
        // Level with an edge and 4 points past its end: that edge is the nearest, 0 away, and
        // the side edge is 4 away.
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 296, y: 200), of: selection) == .top)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 904, y: 200), of: selection) == .top)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 296, y: 600), of: selection) == .bottom)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 904, y: 600), of: selection) == .bottom)
        // 5 points past the end is on nothing.
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 295, y: 200), of: selection) == nil)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 905, y: 200), of: selection) == nil)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 295, y: 600), of: selection) == nil)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 905, y: 600), of: selection) == nil)
    }

    @Test("the nearer edge wins where two are in reach, the left and the right before the others")
    func nearerEdge() {
        // A selection 6 wide: the middle of it is 3 from both sides.
        let thin = CGRect(x: 100, y: 100, width: 6, height: 300)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 101, y: 250), of: thin) == .left)
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 105, y: 250), of: thin) == .right)
        // As near to both: the left one.
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 103, y: 250), of: thin) == .left)
        // The corner of an edge and an edge: as near to the left as to the top.
        #expect(QuickEditGeometry.edge(at: CGPoint(x: 102, y: 102), of: thin) == .left)
    }

    @Test("a small selection can be taken hold of, and its handles take what they reach")
    func smallSelection() {
        let small = CGRect(x: 500, y: 500, width: 20, height: 12)

        // The middle: 10 from the left and the right, 6 from the top and the bottom: the handles
        // of the middles of the edges are within 7 of it, the top one the first.
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 510, y: 506), of: small, handleReach: 7)
                == .handle(.top))
        // A selection too small to have an inside is all handles: every point is a handle.
        let tiny = CGRect(x: 500, y: 500, width: 8, height: 8)
        #expect(
            QuickEditGeometry.target(at: CGPoint(x: 504, y: 504), of: tiny, handleReach: 7)
                != .inside)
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

    @Test("the bar is under the selection with its right edge on the selection's, 8 points away")
    func barBelow() {
        let placement = QuickEditGeometry.placeBar(size: bar, for: selection, within: visible)

        #expect(placement.side == .below)
        #expect(placement.frame == CGRect(x: 420, y: 608, width: 480, height: 40))
    }

    @Test("the bar fits under the selection exactly when its lower edge is 8 points inside")
    func barBelowAtTheLimit() {
        // The lowest the bar can be: 956 − 8 − 40 = 908, so the selection ends at 900.
        let atTheLimit = CGRect(x: 300, y: 500, width: 600, height: 400)
        let justPast = CGRect(x: 300, y: 500, width: 600, height: 401)

        #expect(
            QuickEditGeometry.placeBar(size: bar, for: atTheLimit, within: visible).side == .below)
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: justPast, within: visible).side == .above)
    }

    @Test("a selection so near the top that its label is under it has the bar under the label")
    func barUnderTheLabel() {
        // The label goes above the selection when it has 28 points to go in, and under it when it
        // has not.
        let noRoomAbove = CGRect(x: 300, y: 27, width: 600, height: 300)
        let roomAbove = CGRect(x: 300, y: 28, width: 600, height: 300)

        let under = QuickEditGeometry.placeBar(size: bar, for: noRoomAbove, within: visible)
        let beside = QuickEditGeometry.placeBar(size: bar, for: roomAbove, within: visible)

        #expect(under.side == .below)
        // 27 + 300 + 8 + 28
        #expect(under.frame.minY == 363)
        // 28 + 300 + 8
        #expect(beside.frame.minY == 336)
    }

    @Test("with no room under it the bar is above the selection, above its size label")
    func barAbove() {
        let low = CGRect(x: 300, y: 500, width: 600, height: 440)

        let placement = QuickEditGeometry.placeBar(size: bar, for: low, within: visible)

        #expect(placement.side == .above)
        // 500 − 8 − 28 − 40
        #expect(placement.frame == CGRect(x: 420, y: 424, width: 480, height: 40))
    }

    @Test("the bar fits above exactly when its upper edge is 8 points inside the visible area")
    func barAboveAtTheLimit() {
        // The highest: 33 + 8 = 41, so the selection has to start at 41 + 40 + 28 + 8 = 117.
        let fits = CGRect(x: 300, y: 117, width: 600, height: 830)
        let tooHigh = CGRect(x: 300, y: 116, width: 600, height: 831)

        #expect(QuickEditGeometry.placeBar(size: bar, for: fits, within: visible).side == .above)
        #expect(
            QuickEditGeometry.placeBar(size: bar, for: tooHigh, within: visible).side == .inside)
    }

    @Test("a selection that is the whole display has the bar inside, in the middle, near its foot")
    func barInside() {
        let placement = QuickEditGeometry.placeBar(size: bar, for: display, within: visible)

        #expect(placement.side == .inside)
        // Not 956 − 8 − 40 = 908 under the Dock, if there were one: the lowest the visible area
        // allows, which here is the same, as the Dock is hidden.
        #expect(placement.frame == CGRect(x: 495, y: 908, width: 480, height: 40))
    }

    @Test("inside a selection that nearly fills the display the bar is 8 above its lower edge")
    func barInsideANearlyWholeSelection() {
        let nearlyWhole = CGRect(x: 100, y: 40, width: 1200, height: 900)

        let placement = QuickEditGeometry.placeBar(size: bar, for: nearlyWhole, within: visible)

        #expect(placement.side == .inside)
        // The selection ends 940 down: 940 − 8 − 40, which the visible area lets be. The middle
        // of the selection is at 700.
        #expect(placement.frame == CGRect(x: 460, y: 892, width: 480, height: 40))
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
        #expect(placement.frame.minY == 308)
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
