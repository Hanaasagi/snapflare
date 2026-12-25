import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the layer of the attributes goes (M10.4, ADR-041), on rectangles in the coordinates of
/// the screen, and what its outline is.
@Suite("AttributeLayerGeometry")
struct AttributeLayerGeometryTests {
    /// The display of the probes in F-005: 1470 × 956 with a menu bar, so 1470 × 923 is visible.
    private let visible = CGRect(x: 0, y: 0, width: 1470, height: 923)
    /// The layer of a rectangle or an ellipse, the widest: 512 points and the caret.
    private let size = CGSize(width: 512, height: AttributeLayerGeometry.layerHeight)

    /// A button of a bar that is 52 points high, in a window whose top is at `top`: 14 points
    /// from it, 28 wide and 24 high, `x` from the left of the screen.
    private func button(x: CGFloat, top: CGFloat) -> CGRect {
        CGRect(x: x, y: top - 14 - 24, width: 28, height: 24)
    }

    private func window(minX: CGFloat = 200, top: CGFloat = 800, width: CGFloat = 1000)
        -> CGRect
    {
        CGRect(x: minX, y: top - 700, width: width, height: 700)
    }

    // MARK: The numbers

    @Test("the card is 40 points high, the caret 14 wide and 7 high, 47 together")
    func numbers() {
        #expect(AttributeLayerGeometry.cardHeight == 40)
        #expect(AttributeLayerGeometry.caretWidth == 14)
        #expect(AttributeLayerGeometry.caretHeight == 7)
        #expect(AttributeLayerGeometry.layerHeight == 47)
        #expect(AttributeLayerGeometry.cornerRadius == 10)
        #expect(AttributeLayerGeometry.tipGap == 3)
        #expect(AttributeLayerGeometry.windowMargin == 8)
        #expect(AttributeLayerGeometry.screenMargin == 4)
    }

    @Test("the caret keeps off the rounded corners: 10 for the corner and half of the caret")
    func caretInset() {
        #expect(AttributeLayerGeometry.caretInset == 17)
    }

    // MARK: Above or under

    @Test("above the button, with the tip of the caret 3 points over it, when there is room")
    func above() {
        let anchor = button(x: 500, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.edge == .above)
        #expect(placement.frame.minY == anchor.maxY + 3)
        #expect(placement.frame.size == size)
        // The window's top is 800, so the layer goes 36 points over it.
        #expect(placement.frame.maxY == 836)
    }

    @Test("under the button, with the tip of the caret 3 points under it, at the top of the screen")
    func below() {
        // The window is at the top of the visible area: 923.
        let top = visible.maxY
        let anchor = button(x: 500, top: top)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(top: top), visible: visible, size: size)
        #expect(placement.edge == .below)
        #expect(placement.frame.maxY == anchor.minY - 3)
        #expect(placement.frame.minY == anchor.minY - 3 - size.height)
    }

    @Test("a layer that reaches 4 points from the top of the visible area still goes above")
    func exactlyFitsAbove() {
        // The upper edge of the layer is at 919 = 923 − 4: the button's top is at 919 − 47 − 3.
        let anchor = CGRect(x: 500, y: 869 - 24, width: 28, height: 24)
        #expect(anchor.maxY + 3 + size.height == 919)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.edge == .above)
    }

    @Test("a layer that would reach past that, by a point, goes under the button")
    func oneTooHighAbove() {
        let anchor = CGRect(x: 500, y: 870 - 24, width: 28, height: 24)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.edge == .below)
    }

    @Test("the top is the top of the visible area, whatever the menu bar takes above it")
    func visibleAreaNotAtTheOrigin() {
        // A display that is above the main one, so its coordinates are those of a second display.
        let second = CGRect(x: -300, y: 956, width: 1920, height: 1047)
        let top = second.maxY
        let anchor = button(x: 400, top: top)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(minX: 300, top: top), visible: second, size: size)
        #expect(placement.edge == .below)
        #expect(placement.frame.maxY == anchor.minY - 3)
        let lower = button(x: 400, top: top - 120)
        let again = AttributeLayerGeometry.place(
            anchor: lower, window: window(minX: 300, top: top - 120), visible: second, size: size)
        #expect(again.edge == .above)
    }

    @Test("when there is room neither above nor under, it is under, as high as the display lets it")
    func nowhereToGo() {
        let short = CGRect(x: 0, y: 0, width: 1470, height: 70)
        let anchor = CGRect(x: 500, y: 20, width: 28, height: 24)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(top: 70), visible: short, size: size)
        #expect(placement.edge == .below)
        #expect(placement.frame.minY == short.minY + 4)
    }

    @Test("a button above the visible area has the layer under it, and not above the display")
    func buttonAboveTheVisibleArea() {
        // In full screen the bar reaches into the strip of the menu bar, which the visible area
        // leaves out: the button is above that area, and the layer does not follow it up there.
        let short = CGRect(x: 0, y: 0, width: 1470, height: 70)
        let anchor = CGRect(x: 500, y: 74, width: 28, height: 24)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(top: 100), visible: short, size: size)
        #expect(placement.edge == .below)
        #expect(placement.frame.maxY <= short.maxY - 4)
    }

    // MARK: Sideways

    @Test("its middle is the middle of the button, and the caret is in the middle of it")
    func centered() {
        let anchor = button(x: 700, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.frame.midX == anchor.midX)
        #expect(placement.caretX == size.width / 2)
    }

    @Test("near the left edge of the window it stops 8 points from it, the caret on the button")
    func leftOfTheWindow() {
        // The first tool, 85 points in from the window.
        let anchor = button(x: 285, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.frame.minX == 208)
        #expect(placement.frame.minX + placement.caretX == anchor.midX)
    }

    @Test("near the right edge of the window it stops 8 points from it, the caret on the button")
    func rightOfTheWindow() {
        let anchor = button(x: 1150, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: window(), visible: visible, size: size)
        #expect(placement.frame.maxX == 1192)
        #expect(placement.frame.minX + placement.caretX == anchor.midX)
    }

    @Test("a window narrower than the layer has the layer at its left edge, 8 points in")
    func narrowWindow() {
        let narrow = window(minX: 300, width: 400)
        let anchor = button(x: 500, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: narrow, visible: visible, size: size)
        #expect(placement.frame.minX == 308)
        #expect(placement.frame.maxX > narrow.maxX)
    }

    @Test("a window half off the screen at the left keeps the layer on the screen, 4 points in")
    func leftOfTheScreen() {
        let off = window(minX: -300)
        let anchor = button(x: -250, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: off, visible: visible, size: size)
        #expect(placement.frame.minX == 4)
        // The caret cannot reach the button, which is off the screen, and stops at the corner.
        #expect(placement.caretX == 17)
    }

    @Test("a window half off the screen at the right keeps the layer on the screen, 4 points in")
    func rightOfTheScreen() {
        let off = window(minX: 1000)
        let anchor = button(x: 1900, top: 800)
        let placement = AttributeLayerGeometry.place(
            anchor: anchor, window: off, visible: visible, size: size)
        #expect(placement.frame.maxX == 1466)
        #expect(placement.caretX == size.width - 17)
    }

    @Test("the caret stays 17 points from the corners, and the layer never leaves the screen")
    func sweep() {
        for width in stride(from: 300, through: 1400, by: 100) {
            for minX in stride(from: -200, through: 900, by: 100) {
                for x in stride(from: CGFloat(minX), through: CGFloat(minX + width), by: 20) {
                    let anchor = button(x: x, top: 800)
                    let placement = AttributeLayerGeometry.place(
                        anchor: anchor, window: window(minX: CGFloat(minX), width: CGFloat(width)),
                        visible: visible, size: size)
                    let note = "window \(minX) + \(width), button at \(x)"
                    #expect(placement.caretX >= 17, "\(note)")
                    #expect(placement.caretX <= size.width - 17, "\(note)")
                    #expect(placement.frame.minX >= 4, "\(note)")
                    #expect(placement.frame.maxX <= 1466, "\(note)")
                    if width >= 528 {
                        let left = placement.frame.minX
                        #expect(left >= CGFloat(minX) + 8 || left == 4, "\(note)")
                    }
                }
            }
        }
    }

    // MARK: The outline

    private func outline(_ edge: AttributeLayerGeometry.Edge, caretX: CGFloat = 100) -> CGPath {
        AttributeLayerGeometry.outline(
            size: CGSize(width: 300, height: 47), edge: edge, caretX: caretX)
    }

    @Test("the outline is one closed line that fills the rectangle it is made for")
    func outlineIsOneLine() {
        for edge in [AttributeLayerGeometry.Edge.above, .below] {
            let path = outline(edge)
            var moves = 0
            var closes = 0
            path.applyWithBlock { element in
                switch element.pointee.type {
                case .moveToPoint: moves += 1
                case .closeSubpath: closes += 1
                default: break
                }
            }
            #expect(moves == 1 && closes == 1, "\(edge)")
            let box = path.boundingBoxOfPath
            #expect(abs(box.minX) < 0.001 && abs(box.minY) < 0.001, "\(edge)")
            #expect(abs(box.width - 300) < 0.001 && abs(box.height - 47) < 0.001, "\(edge)")
        }
    }

    @Test("the caret of a layer above the button hangs from the lower edge of the card")
    func caretOnTheLowerEdge() {
        let path = outline(.above)
        // The card is 40 high; the caret is under it, 7 high, with its tip at 100.
        #expect(path.contains(CGPoint(x: 100, y: 20)))
        #expect(path.contains(CGPoint(x: 100, y: 44)))
        #expect(path.contains(CGPoint(x: 100, y: 46.5)))
        #expect(path.contains(CGPoint(x: 105, y: 41)))
        #expect(!path.contains(CGPoint(x: 108, y: 41)))
        #expect(!path.contains(CGPoint(x: 100, y: 48)))
        #expect(!path.contains(CGPoint(x: 120, y: 44)))
    }

    @Test("the caret of a layer under the button stands on the upper edge of the card")
    func caretOnTheUpperEdge() {
        let path = outline(.below)
        // The card is under the top 7 points, which the caret has, with its tip at the top.
        #expect(path.contains(CGPoint(x: 100, y: 30)))
        #expect(path.contains(CGPoint(x: 100, y: 3)))
        #expect(path.contains(CGPoint(x: 100, y: 0.5)))
        #expect(path.contains(CGPoint(x: 105, y: 6)))
        #expect(!path.contains(CGPoint(x: 108, y: 6)))
        #expect(!path.contains(CGPoint(x: 120, y: 3)))
    }

    @Test("the corners of the card are rounded, 10 points")
    func roundedCorners() {
        let above = outline(.above)
        // A point at the very corner of the rectangle is outside the card; one a little way in
        // along the diagonal is inside. The corner circle's middle is 10 in from both edges.
        #expect(!above.contains(CGPoint(x: 1, y: 1)))
        #expect(above.contains(CGPoint(x: 3.5, y: 3.5)))
        #expect(!above.contains(CGPoint(x: 299, y: 1)))
        #expect(!above.contains(CGPoint(x: 1, y: 39)))
        #expect(!above.contains(CGPoint(x: 299, y: 39)))
        #expect(above.contains(CGPoint(x: 296.5, y: 36.5)))
        let below = outline(.below)
        #expect(!below.contains(CGPoint(x: 1, y: 8)))
        #expect(below.contains(CGPoint(x: 3.5, y: 10.5)))
        #expect(!below.contains(CGPoint(x: 1, y: 46)))
        #expect(below.contains(CGPoint(x: 3.5, y: 43.5)))
    }

    @Test("the caret moves with the tip it is given, to either side")
    func caretFollowsTheTip() {
        for caretX in [17, 60, 150, 283] as [CGFloat] {
            let above = outline(.above, caretX: caretX)
            #expect(above.contains(CGPoint(x: caretX, y: 45)), "\(caretX)")
            #expect(!above.contains(CGPoint(x: caretX + 30, y: 45)), "\(caretX)")
            #expect(!above.contains(CGPoint(x: caretX - 30, y: 45)), "\(caretX)")
            let below = outline(.below, caretX: caretX)
            #expect(below.contains(CGPoint(x: caretX, y: 2)), "\(caretX)")
            #expect(!below.contains(CGPoint(x: caretX + 30, y: 2)), "\(caretX)")
        }
    }

    // MARK: Which side first (F-014)

    @Test("asked for under the button, the layer goes under it when it fits there")
    func prefersUnder() {
        let anchor = CGRect(x: 600, y: 600, width: 28, height: 24)

        let placed = AttributeLayerGeometry.place(
            anchor: anchor, window: visible, visible: visible, size: size, prefers: .below)

        #expect(placed.edge == .below)
        // 600 − 3 − 47
        #expect(placed.frame.minY == 550)
    }

    @Test("asked for under the button with no room there, it goes above when that fits")
    func prefersUnderButOnlyAboveFits() {
        // The button is 30 points from the foot of the visible area: nothing fits under it.
        let anchor = CGRect(x: 600, y: 30, width: 28, height: 24)

        let placed = AttributeLayerGeometry.place(
            anchor: anchor, window: visible, visible: visible, size: size, prefers: .below)

        #expect(placed.edge == .above)
        #expect(placed.frame.minY == 57)
    }

    @Test("asked for under the button with room nowhere, it goes above, as high as it can be")
    func prefersUnderWithRoomNowhere() {
        let short = CGRect(x: 0, y: 0, width: 1470, height: 60)
        let anchor = CGRect(x: 600, y: 20, width: 28, height: 24)

        let placed = AttributeLayerGeometry.place(
            anchor: anchor, window: short, visible: short, size: size, prefers: .below)

        #expect(placed.edge == .above)
        #expect(
            placed.frame.minY
                == short.maxY - AttributeLayerGeometry.screenMargin - size.height)
    }

    @Test("under fits exactly when its lower edge is 4 points inside the visible area")
    func underFitsAtTheLimit() {
        // 51 = 4 + 47: the button's lower edge at 54 puts the layer's at 4.
        let fits = CGRect(x: 600, y: 54, width: 28, height: 24)
        let doesNotFit = CGRect(x: 600, y: 53, width: 28, height: 24)

        #expect(
            AttributeLayerGeometry.place(
                anchor: fits, window: visible, visible: visible, size: size, prefers: .below
            ).edge == .below)
        #expect(
            AttributeLayerGeometry.place(
                anchor: doesNotFit, window: visible, visible: visible, size: size, prefers: .below
            ).edge == .above)
    }

    @Test("asked for above, it is what it was before the preference existed")
    func prefersAboveIsTheOldRule() {
        let anchors = [
            CGRect(x: 600, y: 600, width: 28, height: 24),
            CGRect(x: 600, y: 880, width: 28, height: 24),
            CGRect(x: 600, y: 10, width: 28, height: 24),
        ]
        for anchor in anchors {
            let implicit = AttributeLayerGeometry.place(
                anchor: anchor, window: visible, visible: visible, size: size)
            let asked = AttributeLayerGeometry.place(
                anchor: anchor, window: visible, visible: visible, size: size, prefers: .above)

            #expect(implicit == asked)
        }
    }
}
