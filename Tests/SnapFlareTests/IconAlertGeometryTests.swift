import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the alert with the icon in the middle goes on the screen. It is placed as a system alert
/// is: in the middle from left to right, a little above the middle, on the display the mouse is on.
@Suite("IconAlertGeometry")
struct IconAlertGeometryTests {
    /// A display under a menu bar of 25 points, as a laptop's is.
    private let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let size = CGSize(width: 300, height: 340)

    @Test("the alert is in the middle of the display, from left to right")
    func inTheMiddleAcross() {
        let frame = IconAlertGeometry.frame(of: size, in: visible)

        #expect(frame.midX == visible.midX)
    }

    @Test("it is a little above the middle, where a system alert is, and not at the top")
    func aboveTheMiddle() {
        let frame = IconAlertGeometry.frame(of: size, in: visible)

        #expect(frame.midY > visible.midY)
        #expect(frame.maxY < visible.maxY - 100)
    }

    @Test("its edges are on whole points: a position is rounded, a size is rounded up")
    func wholePoints() {
        let frame = IconAlertGeometry.frame(
            of: CGSize(width: 300.4, height: 339.2),
            in: CGRect(x: 0.5, y: 0.25, width: 1439, height: 875))

        #expect(frame.width == 301)
        #expect(frame.height == 340)
        #expect(frame.minX == frame.minX.rounded())
        #expect(frame.minY == frame.minY.rounded())
    }

    @Test("on a display that is not at the origin it is on that display")
    func onAnotherDisplay() {
        let other = CGRect(x: 1440, y: -180, width: 1920, height: 1055)

        let frame = IconAlertGeometry.frame(of: size, in: other)

        #expect(other.contains(frame))
        #expect(frame.midX == other.midX)
    }

    @Test("an alert that is larger than the area is cut to it")
    func largerThanTheArea() {
        let small = CGRect(x: 0, y: 0, width: 200, height: 250)

        let frame = IconAlertGeometry.frame(of: size, in: small)

        #expect(frame == small)
    }

    @Test("it goes to the display that the mouse is on, and to the first one when none holds it")
    func displayOfTheMouse() throws {
        let first = (
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visible: CGRect(x: 0, y: 0, width: 1440, height: 875)
        )
        // A Dock at the left takes 80 points of the second display, and the menu bar 25 at its top.
        let second = (
            frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
            visible: CGRect(x: 1520, y: 0, width: 1840, height: 1055)
        )

        let onSecond = try #require(
            IconAlertGeometry.frame(
                of: size, mouse: CGPoint(x: 2000, y: 500), displays: [first, second]))
        let nowhere = try #require(
            IconAlertGeometry.frame(
                of: size, mouse: CGPoint(x: -50, y: -50), displays: [first, second]))

        #expect(second.visible.contains(onSecond))
        // In the middle of what is usable, not of the display: the Dock is not under the alert.
        #expect(onSecond.midX == second.visible.midX)
        #expect(first.visible.contains(nowhere))
    }

    @Test("with no display there is nowhere to put it")
    func noDisplay() {
        #expect(IconAlertGeometry.frame(of: size, mouse: .zero, displays: []) == nil)
    }
}
