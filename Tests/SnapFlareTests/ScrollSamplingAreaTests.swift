import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollSamplingAreaTests {
    private let laptop = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982))
    /// To the left of the laptop display and lower than its origin, like a second monitor.
    private let monitor = DisplayInfo(
        id: 2, frame: CGRect(x: -1_920, y: -98, width: 1_920, height: 1_080))

    @Test("the area is counted from the top left, in points and in pixels")
    func fromTheTopLeft() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 100, y: 200, width: 300, height: 400), in: laptop, scale: 2))
        // 982 - (200 + 400) = 382 points from the top of the display.
        #expect(area.sourceRect == CGRect(x: 100, y: 382, width: 300, height: 400))
        #expect(area.pixelRect == CGRect(x: 200, y: 764, width: 600, height: 800))
        #expect(area.pixelWidth == 600)
        #expect(area.pixelHeight == 800)
        #expect(area.displayID == 1)
        #expect(area.scale == 2)
    }

    @Test(
        "a display that does not start at the origin of the screens is counted from its own corner")
    func displayAwayFromTheOrigin() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: -1_800, y: 0, width: 400, height: 300), in: monitor, scale: 1))
        // The display spans y from -98 to 982: the area's top edge is at 300, 682 from the top.
        #expect(area.sourceRect == CGRect(x: 120, y: 682, width: 400, height: 300))
        #expect(area.pixelRect == area.sourceRect)
        #expect(area.displayID == 2)
    }

    @Test("the sides are whole pixels, and the size in points follows from them")
    func wholePixels() throws {
        // 0.4 of a point is 0.8 of a pixel on each side of a display with two pixels per point.
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 10.4, y: 20.4, width: 100.2, height: 50.2), in: laptop,
                scale: 2))
        #expect(area.pixelRect.minX == area.pixelRect.minX.rounded())
        #expect(area.pixelRect.minY == area.pixelRect.minY.rounded())
        #expect(area.pixelRect.width == area.pixelRect.width.rounded())
        #expect(area.pixelRect.height == area.pixelRect.height.rounded())
        #expect(area.sourceRect.width * 2 == area.pixelRect.width)
        #expect(area.sourceRect.height * 2 == area.pixelRect.height)
        #expect(area.sourceRect.minX * 2 == area.pixelRect.minX)
        #expect(area.sourceRect.minY * 2 == area.pixelRect.minY)
    }

    @Test("a display with a scale that is not a whole number gets its own pixels")
    func fractionalScale() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 0, y: 882, width: 100, height: 100), in: laptop, scale: 1.5))
        #expect(area.pixelRect == CGRect(x: 0, y: 0, width: 150, height: 150))
        #expect(area.sourceRect == CGRect(x: 0, y: 0, width: 100, height: 100))
    }

    @Test("what is beyond the edges of the display is not part of the area")
    func beyondTheEdges() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: -50, y: -50, width: 200, height: 200), in: laptop, scale: 2))
        // The display is 1,964 pixels high: the area ends at its bottom edge, 300 pixels above it.
        #expect(area.pixelRect == CGRect(x: 0, y: 1_664, width: 300, height: 300))
        #expect(area.sourceRect == CGRect(x: 0, y: 832, width: 150, height: 150))
    }

    @Test("a selection with no pixel on the display, or a display without scale, has no area")
    func noArea() {
        #expect(
            ScrollSamplingArea(
                region: CGRect(x: 100, y: 100, width: 0, height: 50), in: laptop, scale: 2) == nil)
        #expect(
            ScrollSamplingArea(
                region: CGRect(x: 5_000, y: 100, width: 50, height: 50), in: laptop, scale: 2)
                == nil)
        #expect(
            ScrollSamplingArea(
                region: CGRect(x: 100, y: 100, width: 50, height: 50), in: laptop, scale: 0) == nil)
    }
}
