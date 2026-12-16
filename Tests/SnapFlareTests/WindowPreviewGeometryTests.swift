import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the picture of a window is shown while it is edited in place (F-014, M10.6): where the
/// window is, if it is all on a display; moved as little as it takes, if part of it is not; on the
/// display of the click and in the middle of it, if it is on two; and smaller, if it is too large.
@Suite("WindowPreviewGeometry")
struct WindowPreviewGeometryTests {
    typealias Screen = WindowPreviewGeometry.Screen

    /// The built-in display of the development machine, 1470 × 956 points at 2×, with a menu bar
    /// of 33 points at the top and no Dock. Its room for a picture is 8 points in from the sides
    /// and the top, and 60 up from the foot: the bar, its gap and its margin.
    private let main = Screen(
        id: 1, frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
        usable: CGRect(x: 0, y: 0, width: 1470, height: 923), scale: 2)
    /// A display of 1000 × 700 at 1× to the right of it, with a menu bar of 24.
    private let right = Screen(
        id: 2, frame: CGRect(x: 1470, y: 0, width: 1000, height: 700),
        usable: CGRect(x: 1470, y: 0, width: 1000, height: 676), scale: 1)
    /// The same to the left of the main display, which is a place with negative coordinates, and
    /// 100 points up from its foot.
    private let left = Screen(
        id: 3, frame: CGRect(x: -1000, y: 100, width: 1000, height: 700),
        usable: CGRect(x: -1000, y: 100, width: 1000, height: 676), scale: 1)

    private let mouse = CGPoint(x: 200, y: 200)

    private func place(
        _ window: CGRect, size: CGSize? = nil, clickedAt click: CGPoint? = nil,
        on screens: [Screen]
    ) -> WindowPreviewGeometry.Placement? {
        WindowPreviewGeometry.place(
            window: window, pictureSize: size ?? window.size, clickedAt: click ?? mouse,
            on: screens)
    }

    private func isClose(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.5) -> Bool {
        abs(a - b) <= tolerance
    }

    // MARK: Where it is

    @Test("a window that is all on a display stays where it is, whole")
    func staysWhereItIs() throws {
        let window = CGRect(x: 100, y: 200, width: 800, height: 600)

        let placement = try #require(place(window, on: [main, right]))

        #expect(placement.display == 1)
        #expect(placement.frame == window)
        #expect(placement.zoom == 1)
    }

    @Test("a window on the second display stays where it is, on that display")
    func staysOnTheSecondDisplay() throws {
        let window = CGRect(x: 1600, y: 100, width: 500, height: 400)

        let placement = try #require(
            place(window, clickedAt: CGPoint(x: 1700, y: 200), on: [main, right]))

        #expect(placement.display == 2)
        #expect(placement.frame == window)
    }

    @Test("a window that fills the display, under the menu bar and over the Dock, stays too")
    func fillingTheDisplayStays() throws {
        let window = CGRect(x: 0, y: 0, width: 1470, height: 956)

        let placement = try #require(place(window, on: [main]))

        #expect(placement.frame == window)
        #expect(placement.zoom == 1)
    }

    @Test("the top left corner of the window is where the picture is hung, whatever its size")
    func hungByTheTopLeftCorner() throws {
        let window = CGRect(x: 100, y: 200, width: 800, height: 600)

        let placement = try #require(
            place(window, size: CGSize(width: 798, height: 598), on: [main]))

        // The top edge is 800 up, as the window's is.
        #expect(placement.frame == CGRect(x: 100, y: 202, width: 798, height: 598))
    }

    // MARK: Part of it is not on the display

    @Test("a window past the right edge is moved left, as far as the room and no further")
    func movedLeft() throws {
        let window = CGRect(x: 1000, y: 200, width: 800, height: 600)

        let placement = try #require(place(window, on: [main]))

        // The room ends 8 from the edge: 1462, and the picture is 800 wide.
        #expect(placement.frame == CGRect(x: 662, y: 200, width: 800, height: 600))
        #expect(placement.zoom == 1)
        #expect(placement.display == 1)
    }

    @Test("a window past the left edge is moved right")
    func movedRight() throws {
        let window = CGRect(x: -500, y: 200, width: 800, height: 600)

        let placement = try #require(place(window, on: [main]))

        #expect(placement.frame == CGRect(x: 8, y: 200, width: 800, height: 600))
    }

    @Test("a window past the foot is moved up, to leave room for the bar under it")
    func movedUp() throws {
        let window = CGRect(x: 300, y: -200, width: 800, height: 600)

        let placement = try #require(place(window, on: [main]))

        // The bar is 40 high, 12 from the picture and 8 from the foot: 60 up.
        #expect(placement.frame == CGRect(x: 300, y: 60, width: 800, height: 600))
    }

    @Test("a window past the top is moved down, below the menu bar")
    func movedDown() throws {
        let window = CGRect(x: 300, y: 600, width: 800, height: 600)

        let placement = try #require(place(window, on: [main]))

        // The room ends 8 under the menu bar: 923 − 8 = 915, and the picture is 600 high.
        #expect(placement.frame == CGRect(x: 300, y: 315, width: 800, height: 600))
    }

    @Test("a window past a corner is moved on both axes")
    func movedFromACorner() throws {
        let window = CGRect(x: -300, y: 600, width: 800, height: 600)

        let placement = try #require(place(window, on: [main]))

        #expect(placement.frame == CGRect(x: 8, y: 315, width: 800, height: 600))
    }

    @Test("a window that sticks out of a display with nothing beside it is moved on that display")
    func movedAtTheEdgeOfTheDesk() throws {
        // 100 of it past the left edge of the left display, where there is no other.
        let window = CGRect(x: -1100, y: 300, width: 600, height: 300)

        let placement = try #require(
            place(window, clickedAt: CGPoint(x: -800, y: 400), on: [left, main]))

        #expect(placement.display == 3)
        #expect(placement.frame == CGRect(x: -992, y: 300, width: 600, height: 300))
    }

    @Test("a window that only touches another display by less than a point is not on two")
    func aSliverIsNotACrossing() throws {
        // Half a point of it is on the display on the right: not a window that is on two.
        let window = CGRect(x: 1000, y: 100, width: 470.5, height: 300)

        let placement = try #require(place(window, on: [main, right]))

        #expect(placement.display == 1)
        // Moved the least it takes (its right edge to 1462), not put in the middle.
        #expect(placement.frame == CGRect(x: 991.5, y: 100, width: 470.5, height: 300))
    }

    @Test("a window that only touches another display along an edge is on one display")
    func touchingAnEdgeIsNotACrossing() throws {
        // A display above the main one, whose foot is the top of the main display: the window
        // ends where it begins and shares nothing but a line with it.
        let above = Screen(
            id: 6, frame: CGRect(x: 0, y: 956, width: 1470, height: 900),
            usable: CGRect(x: 0, y: 956, width: 1470, height: 877), scale: 2)
        let window = CGRect(x: 100, y: 656, width: 400, height: 300)

        let placement = try #require(place(window, on: [main, above]))

        #expect(placement.display == 1)
        #expect(placement.frame == window)
    }

    @Test("a window that is on no display is moved onto the one under the click")
    func onNoDisplay() throws {
        let window = CGRect(x: 5000, y: 100, width: 400, height: 300)

        let placement = try #require(place(window, on: [main, right]))

        #expect(placement.display == 1)
        #expect(placement.frame == CGRect(x: 1062, y: 100, width: 400, height: 300))
    }

    // MARK: On two displays

    @Test("a window on two displays goes to the display of the click, in the middle of its room")
    func crossingGoesToTheClick() throws {
        // 300 points of it on the main display and 500 on the right one.
        let window = CGRect(x: 1170, y: 100, width: 800, height: 300)

        let onMain = try #require(
            place(window, clickedAt: CGPoint(x: 1300, y: 200), on: [main, right]))
        let onRight = try #require(
            place(window, clickedAt: CGPoint(x: 1700, y: 200), on: [main, right]))

        // The room of the main display is 8 … 1462 across and 60 … 915 up: its middle is
        // (735, 487.5), and the picture is 800 × 300.
        #expect(onMain.display == 1)
        #expect(onMain.zoom == 1)
        #expect(onMain.frame.size == CGSize(width: 800, height: 300))
        #expect(isClose(onMain.frame.midX, 735))
        #expect(isClose(onMain.frame.midY, 487.5))
        // The room of the right display is 1478 … 2462 across and 60 … 668 up.
        #expect(onRight.display == 2)
        #expect(onRight.frame == CGRect(x: 1570, y: 214, width: 800, height: 300))
    }

    @Test("a window on two displays that does not fit the room is made smaller on the same display")
    func crossingAndTooLarge() throws {
        // 1800 across: the right display has room for 984.
        let window = CGRect(x: 1170, y: 100, width: 1800, height: 300)

        let placement = try #require(
            place(window, clickedAt: CGPoint(x: 1700, y: 200), on: [main, right]))

        #expect(placement.display == 2)
        #expect(isClose(placement.zoom, 984.0 / 1800, within: 0.0001))
        #expect(isClose(placement.frame.width, 984))
        #expect(isClose(placement.frame.height, 300 * 984.0 / 1800))
        #expect(isClose(placement.frame.midX, 1970))
        #expect(isClose(placement.frame.midY, 364))
    }

    @Test(
        "displays with negative coordinates, and another density, are worked out in their own points"
    )
    func crossingAtNegativeCoordinates() throws {
        // 300 points on the left display, which has its origin at (−1000, 100), and 300 on the
        // main one.
        let window = CGRect(x: -300, y: 300, width: 600, height: 300)

        let placement = try #require(
            place(window, clickedAt: CGPoint(x: -100, y: 400), on: [main, left]))

        // The room of the left display is −992 … −8 across and 160 … 768 up: the middle is
        // (−500, 464).
        #expect(placement.display == 3)
        #expect(placement.frame == CGRect(x: -800, y: 314, width: 600, height: 300))
    }

    // MARK: Too large

    @Test("a window wider than the room is made smaller, all in proportion, in the middle of it")
    func tooWide() throws {
        let window = CGRect(x: 200, y: 100, width: 2000, height: 600)

        let placement = try #require(place(window, on: [main]))

        // The room is 1454 wide: 1454 / 2000 of it.
        let zoom: CGFloat = 1454.0 / 2000
        #expect(isClose(placement.zoom, zoom, within: 0.0001))
        #expect(isClose(placement.frame.width, 1454))
        #expect(isClose(placement.frame.height, 600 * zoom))
        #expect(isClose(placement.frame.midX, 735))
        #expect(isClose(placement.frame.midY, 487.5))
    }

    @Test("a window higher than the room is made smaller by its height")
    func tooHigh() throws {
        let window = CGRect(x: 200, y: -100, width: 600, height: 1000)

        let placement = try #require(place(window, on: [main]))

        // The room is 855 high.
        let zoom: CGFloat = 855.0 / 1000
        #expect(isClose(placement.zoom, zoom, within: 0.0001))
        #expect(isClose(placement.frame.height, 855))
        #expect(isClose(placement.frame.width, 600 * zoom))
        #expect(isClose(placement.frame.midX, 735))
        #expect(isClose(placement.frame.midY, 487.5))
    }

    @Test("a picture is never made larger than it is")
    func neverLarger() throws {
        let window = CGRect(x: 1400, y: 100, width: 100, height: 80)

        let placement = try #require(place(window, on: [main]))

        #expect(placement.zoom == 1)
        #expect(placement.frame.size == CGSize(width: 100, height: 80))
    }

    // MARK: On the pixels

    @Test("a picture that is moved goes to a pixel of its display, 2× and 1×")
    func onThePixels() throws {
        // Pictures whose edges are not on a pixel, which have to be moved.
        let moved = try #require(
            place(CGRect(x: 1000, y: 200.25, width: 799.75, height: 600), on: [main]))
        let onRight = try #require(
            place(
                CGRect(x: 2200, y: 100.4, width: 399.6, height: 300),
                clickedAt: CGPoint(x: 2300, y: 200), on: [main, right]))

        #expect((moved.frame.minX * 2).rounded() == moved.frame.minX * 2)
        #expect((moved.frame.minY * 2).rounded() == moved.frame.minY * 2)
        // The display on the right has one pixel to the point, counted from its own corner.
        #expect(onRight.frame.minX == onRight.frame.minX.rounded())
        #expect(onRight.frame.minY == onRight.frame.minY.rounded())
    }

    // MARK: What it is given

    @Test("the part of a display that is usable is the whole of it when nothing is said")
    func emptyUsableIsTheWholeDisplay() throws {
        let bare = Screen(id: 1, frame: main.frame, usable: .zero, scale: 2)
        let window = CGRect(x: 1000, y: 200, width: 800, height: 600)

        let placement = try #require(place(window, on: [bare]))

        #expect(placement.frame == CGRect(x: 662, y: 200, width: 800, height: 600))
    }

    @Test("a display that does not say how many pixels it has is taken for one pixel to the point")
    func noDensityIsOnePixelToThePoint() throws {
        let unsaid = Screen(id: 5, frame: main.frame, usable: main.usable, scale: 0)

        let placement = try #require(
            place(CGRect(x: 1000, y: 200.4, width: 800.3, height: 600), on: [unsaid]))

        // Moved in from the right edge: 1462 − 800.3 across, on a whole point.
        #expect(placement.frame.minX == 662)
        #expect(placement.frame.minY == 200)
    }

    @Test("a display that is smaller than the margins is all room")
    func tinyDisplay() throws {
        let tiny = Screen(
            id: 4, frame: CGRect(x: 0, y: 0, width: 50, height: 50),
            usable: CGRect(x: 0, y: 0, width: 50, height: 50), scale: 1)

        let placement = try #require(place(CGRect(x: 0, y: 0, width: 100, height: 100), on: [tiny]))

        #expect(placement.zoom == 0.5)
        #expect(placement.frame == CGRect(x: 0, y: 0, width: 50, height: 50))
    }

    @Test("with no display or no picture there is nowhere to put it")
    func nothingToPlace() {
        let window = CGRect(x: 100, y: 200, width: 800, height: 600)

        #expect(place(window, on: []) == nil)
        #expect(place(window, size: .zero, on: [main]) == nil)
        #expect(place(window, size: CGSize(width: 100, height: 0), on: [main]) == nil)
    }
}
