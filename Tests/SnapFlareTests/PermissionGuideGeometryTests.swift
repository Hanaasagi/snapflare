import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PermissionGuideGeometry")
struct PermissionGuideGeometryTests {
    typealias Geometry = PermissionGuideGeometry

    /// The card of the probe: 420 points wide and 110 high.
    private static let size = CGSize(width: 420, height: 110)
    /// The display the probes ran on, 1470 × 956 points, with the menu bar taking 33 at the top.
    private static let display = Geometry.Display(
        frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
        visibleFrame: CGRect(x: 0, y: 0, width: 1470, height: 923))
    private static let visible = display.visibleFrame

    private func place(
        _ window: CGRect, previous: Geometry.Placement? = nil, visible: CGRect = visible
    ) -> Geometry.Result {
        Geometry.place(size: Self.size, window: window, visible: visible, previous: previous)
    }

    // MARK: From the window server to the screen

    @Test("the frame of the window server is turned over, from the top of the primary display")
    func screenFrame() {
        let frame = Geometry.screenFrame(
            fromWindowServer: CGRect(x: 196, y: 302, width: 723, height: 575), primaryHeight: 956)
        #expect(frame == CGRect(x: 196, y: 79, width: 723, height: 575))
    }

    // MARK: Which display

    private static let second = Geometry.Display(
        frame: CGRect(x: 1470, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1470, y: 0, width: 1920, height: 1047))

    @Test("the display is the one that holds the center of the window")
    func displayOfTheCenter() {
        let onSecond = CGRect(x: 1800, y: 200, width: 723, height: 575)
        #expect(
            Geometry.visibleFrame(for: onSecond, in: [Self.display, Self.second])
                == Self.second.visibleFrame)
        let onFirst = CGRect(x: 100, y: 200, width: 723, height: 575)
        #expect(
            Geometry.visibleFrame(for: onFirst, in: [Self.display, Self.second])
                == Self.display.visibleFrame)
    }

    @Test("a window that straddles two displays belongs to the one with its center")
    func straddling() {
        // Its center, x = 1470 + 10, is on the second display.
        let window = CGRect(x: 1470 - 351, y: 200, width: 723, height: 575)
        #expect(
            Geometry.visibleFrame(for: window, in: [Self.display, Self.second])
                == Self.second.visibleFrame)
    }

    @Test("a window whose center is on no display gets the main display")
    func centerOutside() {
        let window = CGRect(x: -900, y: 81, width: 723, height: 575)
        #expect(
            Geometry.visibleFrame(for: window, in: [Self.display, Self.second])
                == Self.display.visibleFrame)
    }

    @Test("with no display there is no usable area")
    func noDisplay() {
        #expect(Geometry.visibleFrame(for: .zero, in: []) == nil)
    }

    // MARK: Places, with the windows of the probes

    @Test(
        "the window where System Settings opens has no room below it, so the card goes to its right"
    )
    func defaultWindow() {
        // 723 × 575 at (196, 302) in the coordinates of the window server on a 956-point display.
        let window = Geometry.screenFrame(
            fromWindowServer: CGRect(x: 196, y: 302, width: 723, height: 575), primaryHeight: 956)
        let result = place(window)
        #expect(result.placement == .right)
        #expect(result.frame == CGRect(x: 927, y: 544, width: 420, height: 110))
    }

    @Test("the tallest window leaves no room below it either")
    func tallestWindow() {
        let window = Geometry.screenFrame(
            fromWindowServer: CGRect(x: 39, y: 33, width: 723, height: 923), primaryHeight: 956)
        let result = place(window)
        #expect(result.placement == .right)
        // The top of the card lines up with the top of the window, brought inside the usable area.
        #expect(result.frame == CGRect(x: 770, y: 801, width: 420, height: 110))
    }

    @Test("a window half off the screen, with its center still on it, gets a card inside")
    func halfOffScreen() {
        let window = Geometry.screenFrame(
            fromWindowServer: CGRect(x: 116, y: 700, width: 723, height: 470), primaryHeight: 956)
        let result = place(window)
        #expect(result.placement == .right)
        #expect(result.frame.minY >= Self.visible.minY + Geometry.inset)
        #expect(Self.visible.contains(result.frame))
    }

    @Test("a window with its center on no display gets a card on the main display")
    func windowOffAllDisplays() {
        let window = Geometry.screenFrame(
            fromWindowServer: CGRect(x: -500, y: 300, width: 723, height: 575), primaryHeight: 956)
        let visible = Geometry.visibleFrame(for: window, in: [Self.display])
        #expect(visible == Self.visible)
        let result = place(window, visible: visible ?? .zero)
        #expect(Self.visible.insetBy(dx: Geometry.inset, dy: Geometry.inset).contains(result.frame))
    }

    @Test("with room below, the card is below the window, its right edges lined up")
    func below() {
        let window = CGRect(x: 200, y: 300, width: 723, height: 400)
        let result = place(window)
        #expect(result.placement == .below)
        #expect(result.frame == CGRect(x: 503, y: 182, width: 420, height: 110))
        #expect(result.frame.maxY + Geometry.gap == window.minY)
    }

    @Test("below needs the card, the gap and the inset: 130 points for a card of 110")
    func belowNeeds130() {
        let enough = CGRect(x: 200, y: 130, width: 723, height: 400)
        #expect(place(enough).placement == .below)
        let short = CGRect(x: 200, y: 129, width: 723, height: 400)
        #expect(place(short).placement == .right)
    }

    @Test("beside the window a card needs the gap and the inset too, to the point")
    func besideNeedsToThePoint() {
        // No room below: the window is near the bottom of the usable area.
        // To the right the window ends at 1030, and 1030 + 8 + 420 = 1458 = 1470 - 12.
        let right = CGRect(x: 307, y: 100, width: 723, height: 575)
        #expect(place(right).placement == .right)
        #expect(place(right.offsetBy(dx: 1, dy: 0)).placement != .right)
        // To the left the window starts at 440, and 440 - 8 - 420 = 12.
        let left = CGRect(x: 440, y: 100, width: 723, height: 575)
        #expect(place(left).placement == .left)
        #expect(place(left.offsetBy(dx: -1, dy: 0)).placement != .left)
    }

    @Test("the numbers of the spec: a card 420 wide, 8 from the window, 12 from the edge")
    func numbers() {
        #expect(Geometry.cardWidth == 420)
        #expect(Geometry.gap == 8)
        #expect(Geometry.inset == 12)
        #expect(Geometry.hysteresis == 24)
        #expect(Geometry.tipHeight == 6)
    }

    @Test("with no room below or to the right, the card goes to the left")
    func left() {
        // Close to the right edge and to the bottom of the usable area.
        let window = CGRect(x: 600, y: 60, width: 723, height: 400)
        let result = place(window)
        #expect(result.placement == .left)
        #expect(result.frame == CGRect(x: 172, y: 350, width: 420, height: 110))
        #expect(result.frame.maxX + Geometry.gap == window.minX)
    }

    @Test("with no room anywhere beside the window, the card goes inside it, at the bottom")
    func inside() {
        let result = place(Self.visible)
        #expect(result.placement == .inside)
        #expect(result.frame == CGRect(x: 1038, y: 12, width: 420, height: 110))
    }

    @Test("a card is kept inside the usable area, with the inset from its edge")
    func clamped() {
        // A narrow window at the left edge: its right edge minus the card would be off the screen.
        let window = CGRect(x: 0, y: 300, width: 300, height: 200)
        let result = place(window)
        #expect(result.placement == .below)
        #expect(result.frame.minX == Self.visible.minX + Geometry.inset)
    }

    @Test("the frame is on whole points")
    func wholePoints() {
        let window = CGRect(x: 200.4, y: 300.6, width: 723, height: 400.3)
        let result = place(window)
        #expect(result.frame.minX == result.frame.minX.rounded())
        #expect(result.frame.minY == result.frame.minY.rounded())
        #expect(result.frame.size == Self.size)
    }

    @Test("the card is as large as it is asked to be")
    func sizeIsKept() {
        let tall = CGSize(width: 420, height: 160)
        let window = CGRect(x: 200, y: 300, width: 723, height: 400)
        let result = Geometry.place(size: tall, window: window, visible: Self.visible)
        #expect(result.frame.size == tall)
        #expect(result.frame.maxY + Geometry.gap == window.minY)
    }

    // MARK: Hysteresis

    /// A window `distance` points above the bottom of the usable area, in the middle of the
    /// display, wide enough for a card beside it.
    private func window(distance: CGFloat) -> CGRect {
        CGRect(x: 200, y: distance, width: 723, height: 500)
    }

    @Test("a window that is dragged past the edge of the room does not make the card jump")
    func probeSequence() {
        // The second probe: the lower edge of the window 117, 130, 117 and 128 points from the
        // bottom, and a card that needs 130 to be below. It jumped between below and right 26
        // times in 45 changes, each less than half a second after the last.
        var previous: Geometry.Placement?
        var placements: [Geometry.Placement] = []
        for distance in [117, 130, 117, 128, 130, 129, 130] as [CGFloat] {
            let result = place(window(distance: distance), previous: previous)
            previous = result.placement
            placements.append(result.placement)
        }
        #expect(placements == Array(repeating: .right, count: 7))
    }

    @Test("the card that is below stays below as long as it has room, and not a point more")
    func staysBelow() {
        var previous: Geometry.Placement?
        for distance in [200, 140, 131, 130] as [CGFloat] {
            let result = place(window(distance: distance), previous: previous)
            previous = result.placement
            #expect(result.placement == .below, "at \(distance)")
        }
        #expect(place(window(distance: 129), previous: previous).placement == .right)
    }

    @Test("the card that went to the side comes back below when it has the margin, and not before")
    func comesBackWithMargin() {
        let margin = Geometry.hysteresis
        #expect(
            place(window(distance: 130 + margin - 1), previous: .right).placement == .right)
        #expect(place(window(distance: 130 + margin), previous: .right).placement == .below)
    }

    @Test("a card that has no room where it was leaves, with no margin")
    func leavesWhenItMust() {
        #expect(place(window(distance: 100), previous: .below).placement == .right)
        // To the left, when the right side has gone too.
        let atTheRight = CGRect(x: 600, y: 60, width: 723, height: 400)
        #expect(place(atTheRight, previous: .right).placement == .left)
    }

    @Test("a card that is inside goes to a better place when there is one with the margin")
    func insideLeaves() {
        let window = CGRect(x: 200, y: 300, width: 723, height: 400)
        #expect(place(window, previous: .inside).placement == .below)
    }

    @Test("the margin keeps the card on the left while the right has only a little room")
    func sideSticks() {
        // A narrow window with no room below. Room on the right for 1448 - 1458 points: the
        // card fits, but not with the margin of 24.
        let narrow = CGRect(x: 720, y: 60, width: 300, height: 400)
        #expect(place(narrow).placement == .right)
        #expect(place(narrow, previous: .left).placement == .left)
        // With the margin to spare, the card goes back to the right.
        let moved = CGRect(x: 700, y: 60, width: 300, height: 400)
        #expect(place(moved, previous: .left).placement == .right)
    }

    // MARK: The window of the card

    @Test("the window of the card has a band for the tip on the side that faces the window")
    func panelFrame() {
        let card = CGRect(x: 500, y: 200, width: 420, height: 110)
        let tip = Geometry.tipHeight
        #expect(
            Geometry.panelFrame(forCard: card, placement: .below)
                == CGRect(x: 500, y: 200, width: 420, height: 110 + tip))
        #expect(
            Geometry.panelFrame(forCard: card, placement: .right)
                == CGRect(x: 500 - tip, y: 200, width: 420 + tip, height: 110))
        #expect(
            Geometry.panelFrame(forCard: card, placement: .left)
                == CGRect(x: 500, y: 200, width: 420 + tip, height: 110))
        #expect(Geometry.panelFrame(forCard: card, placement: .inside) == card)
    }
}
