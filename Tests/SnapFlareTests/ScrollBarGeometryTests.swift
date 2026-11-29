import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollBarGeometryTests {
    private let display = CGRect(x: 0, y: 0, width: 1_512, height: 982)
    private let size = ScrollBarGeometry.size

    // MARK: Placement

    @Test("the bar goes below the selection, centered on it, when there is room")
    func below() {
        let region = CGRect(x: 400, y: 300, width: 600, height: 400)
        let placement = ScrollBarGeometry.placement(for: region, in: display)
        #expect(placement.side == .below)
        #expect(placement.frame.size == size)
        #expect(placement.frame.midX == region.midX)
        #expect(placement.frame.maxY == region.minY - ScrollBarGeometry.gap)
    }

    @Test("with just enough room below, it is below; with a point less, it is above")
    func theEdgeOfTheRoom() {
        let room = size.height + ScrollBarGeometry.gap
        let enough = CGRect(x: 400, y: room, width: 600, height: 300)
        #expect(ScrollBarGeometry.placement(for: enough, in: display).side == .below)
        let notEnough = CGRect(x: 400, y: room - 1, width: 600, height: 300)
        #expect(ScrollBarGeometry.placement(for: notEnough, in: display).side == .above)
    }

    @Test("with just enough room above, it is above; with a point less, it is inside")
    func theEdgeOfTheRoomAbove() {
        // The selection starts at the bottom of the display, so there is no room below.
        let room = size.height + ScrollBarGeometry.gap
        let enough = CGRect(x: 400, y: 0, width: 600, height: display.maxY - room)
        #expect(ScrollBarGeometry.placement(for: enough, in: display).side == .above)
        let notEnough = CGRect(x: 400, y: 0, width: 600, height: display.maxY - room + 1)
        #expect(ScrollBarGeometry.placement(for: notEnough, in: display).side == .inside)
    }

    @Test("without room below it goes above, the same distance from the selection")
    func above() {
        let region = CGRect(x: 400, y: 20, width: 600, height: 300)
        let placement = ScrollBarGeometry.placement(for: region, in: display)
        #expect(placement.side == .above)
        #expect(placement.frame.minY == region.maxY + ScrollBarGeometry.gap)
        #expect(placement.frame.midX == region.midX)
    }

    @Test("with no room on either side it sits inside the selection, near its bottom")
    func inside() {
        let region = CGRect(x: 100, y: 20, width: 300, height: 940)
        let placement = ScrollBarGeometry.placement(for: region, in: display)
        #expect(placement.side == .inside)
        #expect(placement.frame.minY == region.minY + ScrollBarGeometry.inset)
        #expect(display.contains(placement.frame))
    }

    @Test("the bar stays inside the usable part of the display, not only the display")
    func usableBounds() {
        // A Dock 80 points high at the bottom.
        let usable = CGRect(x: 0, y: 80, width: 1_512, height: 902)
        let region = CGRect(x: 400, y: 120, width: 600, height: 400)
        let placement = ScrollBarGeometry.placement(for: region, in: usable)
        // Below would be at 54, under the Dock's top edge.
        #expect(placement.side == .above)
        #expect(usable.contains(placement.frame))
    }

    @Test("a selection that reaches under the Dock still gets a bar inside the usable part")
    func insideAboveTheDock() {
        let usable = CGRect(x: 0, y: 80, width: 1_512, height: 902)
        let region = CGRect(x: 100, y: -50, width: 300, height: 1_100)
        let placement = ScrollBarGeometry.placement(for: region, in: usable)
        #expect(placement.side == .inside)
        #expect(placement.frame.minY == usable.minY + ScrollBarGeometry.inset)
        #expect(usable.contains(placement.frame))
    }

    @Test("the bar is kept inside the display from side to side")
    func clampedAcrossTheDisplay() {
        let left = ScrollBarGeometry.placement(
            for: CGRect(x: 0, y: 300, width: 100, height: 100), in: display)
        #expect(left.frame.minX == 0)
        let right = ScrollBarGeometry.placement(
            for: CGRect(x: 1_450, y: 300, width: 62, height: 100), in: display)
        #expect(right.frame.maxX == display.maxX)
        #expect(left.side == .below && right.side == .below)
    }

    @Test("a display narrower than the bar gets the bar at its left edge")
    func narrowerThanTheBar() {
        let narrow = CGRect(x: 40, y: 0, width: 300, height: 600)
        let placement = ScrollBarGeometry.placement(
            for: CGRect(x: 100, y: 300, width: 100, height: 100), in: narrow)
        #expect(placement.frame.minX == 40)
    }

    @Test("a display lower than the bar gets the bar at its bottom edge")
    func lowerThanTheBar() {
        let low = CGRect(x: 0, y: 100, width: 800, height: 40)
        let placement = ScrollBarGeometry.placement(
            for: CGRect(x: 100, y: 100, width: 300, height: 40), in: low)
        #expect(placement.side == .inside)
        #expect(placement.frame.minY == low.minY)
    }

    @Test("a display away from the origin of the screens works the same")
    func displayAwayFromTheOrigin() {
        let monitor = CGRect(x: -1_920, y: -98, width: 1_920, height: 1_080)
        let region = CGRect(x: -1_500, y: 200, width: 400, height: 300)
        let placement = ScrollBarGeometry.placement(for: region, in: monitor)
        #expect(placement.side == .below)
        #expect(placement.frame.midX == region.midX)
        #expect(monitor.contains(placement.frame))
    }

    // MARK: Inside the bar

    @Test("the sizes are the ones of the spec: a bar of 480 by 56 points, and what is in it")
    func theNumbersOfTheSpec() {
        #expect(ScrollBarGeometry.size == CGSize(width: 480, height: 56))
        #expect(ScrollBarGeometry.gap == 10)
        #expect(ScrollBarGeometry.inset == 10)
        #expect(ScrollBarGeometry.padding == 12)
        #expect(ScrollBarGeometry.iconSide == 16)
        #expect(ScrollBarGeometry.buttonHeight == 28)
        #expect(ScrollBarGeometry.buttonSpacing == 8)
        let widths = ScrollBarGeometry.Button.allCases.map { ScrollBarGeometry.frame(of: $0).width }
        #expect(widths == [70, 62, 60])
    }

    private var everyPart: [CGRect] {
        [ScrollBarGeometry.iconFrame, ScrollBarGeometry.textFrame]
            + ScrollBarGeometry.Button.allCases.map { ScrollBarGeometry.frame(of: $0) }
    }

    @Test("every part is inside the bar, and no two parts overlap")
    func partsFit() {
        let bar = CGRect(origin: .zero, size: size)
        for part in everyPart {
            #expect(bar.contains(part), "\(part)")
        }
        for (index, part) in everyPart.enumerated() {
            for other in everyPart.dropFirst(index + 1) {
                #expect(!part.intersects(other), "\(part) and \(other)")
            }
        }
    }

    @Test("the buttons are in a row at the right, with Done last and a space between them")
    func buttonRow() {
        let reselect = ScrollBarGeometry.frame(of: .reselect)
        let cancel = ScrollBarGeometry.frame(of: .cancel)
        let done = ScrollBarGeometry.frame(of: .done)
        #expect(done.maxX == size.width - ScrollBarGeometry.padding)
        #expect(cancel.maxX == done.minX - ScrollBarGeometry.buttonSpacing)
        #expect(reselect.maxX == cancel.minX - ScrollBarGeometry.buttonSpacing)
        for button in [reselect, cancel, done] {
            #expect(button.midY == size.height / 2)
            #expect(button.height == ScrollBarGeometry.buttonHeight)
        }
    }

    @Test("the text has the room between the icon and the first button")
    func textRoom() {
        let text = ScrollBarGeometry.textFrame
        #expect(text.minX == ScrollBarGeometry.iconFrame.maxX + 8)
        #expect(
            text.maxX == ScrollBarGeometry.frame(of: .reselect).minX - ScrollBarGeometry.padding)
        // Room for a line of 25 characters at 13 points.
        #expect(text.width >= 190)
    }

    @Test("a point in a button finds that button, and a point between buttons finds none")
    func hitTesting() {
        for button in ScrollBarGeometry.Button.allCases {
            let frame = ScrollBarGeometry.frame(of: button)
            #expect(ScrollBarGeometry.button(at: CGPoint(x: frame.midX, y: frame.midY)) == button)
            #expect(ScrollBarGeometry.button(at: CGPoint(x: frame.minX, y: frame.minY)) == button)
        }
        let cancel = ScrollBarGeometry.frame(of: .cancel)
        let done = ScrollBarGeometry.frame(of: .done)
        let gap = CGPoint(x: (cancel.maxX + done.minX) / 2, y: cancel.midY)
        #expect(ScrollBarGeometry.button(at: gap) == nil)
        #expect(ScrollBarGeometry.button(at: CGPoint(x: 5, y: 5)) == nil)
        #expect(
            ScrollBarGeometry.button(at: CGPoint(x: done.midX, y: done.maxY + 1)) == nil)
    }
}
