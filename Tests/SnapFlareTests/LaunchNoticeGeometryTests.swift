import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the notice that says SnapFlare is running goes (F-015): on the display the mouse is on,
/// at the top and in the middle of what the menu bar leaves.
@Suite("LaunchNoticeGeometry")
struct LaunchNoticeGeometryTests {
    private let notice = CGSize(width: 260, height: 72)

    // MARK: Which display

    @Test("the display that holds the mouse")
    func holdingTheMouse() {
        let frames = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        ]

        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 100, y: 100), in: frames) == 0)
        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 1500, y: 500), in: frames)
                == 1)
    }

    @Test("a display to the left of the main one has negative coordinates, and is found as well")
    func toTheLeft() {
        let frames = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: -1920, y: -100, width: 1920, height: 1080),
        ]

        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: -500, y: 300), in: frames)
                == 1)
    }

    @Test("a mouse that is on no display, or on the far edge of one, gets the first display")
    func onNone() {
        let frames = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        ]

        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 9000, y: 9000), in: frames)
                == 0)
        // The right edge of the second display is outside its frame.
        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 3360, y: 10), in: frames) == 0)
    }

    @Test("with one display, that is the one, wherever the mouse is")
    func oneDisplay() {
        let frames = [CGRect(x: 0, y: 0, width: 1440, height: 900)]

        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 100, y: 100), in: frames) == 0)
        #expect(
            LaunchNoticeGeometry.displayIndex(containing: CGPoint(x: 9000, y: 9000), in: frames)
                == 0)
    }

    @Test("with no display there is none to choose")
    func noDisplays() {
        #expect(LaunchNoticeGeometry.displayIndex(containing: .zero, in: []) == nil)
    }

    // MARK: Frame

    @Test("in the middle, 24 points under the top of the area the menu bar leaves")
    func topAndMiddle() {
        // A display of 1440 × 900 whose menu bar takes the top 25 points.
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)

        let frame = LaunchNoticeGeometry.frame(of: notice, in: visible)

        #expect(frame == CGRect(x: 590, y: 779, width: 260, height: 72))
        #expect(visible.maxY - frame.maxY == LaunchNoticeGeometry.topInset)
        #expect(frame.midX == visible.midX)
    }

    @Test("on a display that is not at the origin, it is in the middle of that display")
    func onAnotherDisplay() {
        let visible = CGRect(x: -1920, y: -100, width: 1920, height: 1055)

        let frame = LaunchNoticeGeometry.frame(of: notice, in: visible)

        #expect(frame == CGRect(x: -1090, y: 859, width: 260, height: 72))
    }

    @Test("on whole points in position and in size, so that the edges are sharp")
    func wholePoints() {
        // Half a point is left over on both sides: 590.5 across, and 780.5 up.
        let visible = CGRect(x: 0, y: 0, width: 1441, height: 875.5)

        let frame = LaunchNoticeGeometry.frame(of: CGSize(width: 260, height: 71), in: visible)

        #expect(frame == CGRect(x: 591, y: 781, width: 260, height: 71))
    }

    @Test("a size that is not whole is made larger, to the next whole point, never smaller")
    func sizeIsRoundedUp() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)

        let frame = LaunchNoticeGeometry.frame(of: CGSize(width: 259.4, height: 70.2), in: visible)

        #expect(frame.size == CGSize(width: 260, height: 71))
    }

    @Test("a notice wider than the display is as wide as it and no more")
    func tooWide() {
        let visible = CGRect(x: 0, y: 0, width: 200, height: 400)

        let frame = LaunchNoticeGeometry.frame(of: notice, in: visible)

        #expect(frame.minX == 0)
        #expect(frame.width == 200)
    }

    @Test("a display too low for the notice keeps it on the display")
    func tooLow() {
        let visible = CGRect(x: 0, y: 0, width: 800, height: 60)

        let frame = LaunchNoticeGeometry.frame(of: notice, in: visible)

        #expect(frame.minY == 0)
        #expect(frame.height == 60)
    }
}
