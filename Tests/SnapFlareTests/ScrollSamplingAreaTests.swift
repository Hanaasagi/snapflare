import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollSamplingAreaTests {
    private let laptop = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982))
    /// To the left of the laptop display and lower than its origin, like a second monitor.
    private let monitor = DisplayInfo(
        id: 2, frame: CGRect(x: -1_920, y: -98, width: 1_920, height: 1_080))

    @Test("the area is counted from the top left, in pixels")
    func fromTheTopLeft() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 100, y: 200, width: 300, height: 400), in: laptop, scale: 2))
        // 982 - (200 + 400) = 382 points from the top of the display.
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
        #expect(area.pixelRect == CGRect(x: 120, y: 682, width: 400, height: 300))
        #expect(area.displayID == 2)
    }

    @Test("the sides are whole pixels")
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
    }

    @Test("a display with a scale that is not a whole number gets its own pixels")
    func fractionalScale() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 0, y: 882, width: 100, height: 100), in: laptop, scale: 1.5))
        #expect(area.pixelRect == CGRect(x: 0, y: 0, width: 150, height: 150))
    }

    @Test("what is beyond the edges of the display is not part of the area")
    func beyondTheEdges() throws {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: -50, y: -50, width: 200, height: 200), in: laptop, scale: 2))
        // The display is 1,964 pixels high: the area ends at its bottom edge, 300 pixels above it.
        #expect(area.pixelRect == CGRect(x: 0, y: 1_664, width: 300, height: 300))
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

    // MARK: Cutting the area out of the picture of the display

    /// A display of 10 by 6 points with two pixels per point, so 20 by 12 pixels, and an area
    /// of 8 by 5 pixels that starts at the pixel (4, 5).
    private let small = DisplayInfo(id: 3, frame: CGRect(x: 0, y: 0, width: 10, height: 6))

    private func smallArea() throws -> ScrollSamplingArea {
        let area = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 2, y: 1, width: 4, height: 2.5), in: small, scale: 2))
        #expect(area.pixelRect == CGRect(x: 4, y: 5, width: 8, height: 5))
        return area
    }

    /// A picture of 20 by 12 pixels in which every pixel has a value of its own.
    private func displayPicture() -> CGImage {
        var bytes: [UInt8] = []
        for y in 0..<12 {
            for x in 0..<20 {
                bytes += [UInt8(x * 10 + 1), UInt8(y * 20 + 2), UInt8(x + y + 3), 255]
            }
        }
        return ScrollPicture.image(bytes: bytes, width: 20, height: 12)
    }

    @Test("the cut has the pixels of the area, exactly, and no others")
    func cutIsTheAreaExactly() throws {
        let area = try smallArea()
        let display = displayPicture()
        let all = ScrollPicture.bytes(of: display)

        let cut = try #require(area.cut(from: display))

        var expected: [UInt8] = []
        for y in 5..<10 {
            expected += all[(y * 20 + 4) * 4..<(y * 20 + 12) * 4]
        }
        #expect(cut.width == 8)
        #expect(cut.height == 5)
        #expect(ScrollPicture.bytes(of: cut) == expected)
    }

    @Test("the cut keeps the color space of the picture it is cut from")
    func cutKeepsTheColorSpace() throws {
        let area = try smallArea()
        let cut = try #require(area.cut(from: displayPicture()))

        #expect(cut.colorSpace?.name == CGColorSpace.sRGB)
    }

    @Test("the cut holds only its own pixels, so the picture of the whole display can be let go")
    func cutHoldsOnlyItsOwnPixels() throws {
        let area = try smallArea()
        let cut = try #require(area.cut(from: displayPicture()))

        // A picture that was cropped, not copied, keeps the data of the whole picture.
        let held = try #require(cut.dataProvider?.data)
        #expect(CFDataGetLength(held) == cut.bytesPerRow * cut.height)
    }

    @Test("an area that is not inside the picture of the display has no cut")
    func cutOutsideThePicture() throws {
        let area = try smallArea()
        // The picture of a display of other pixels, as after a change of the display's mode.
        let narrow = ScrollPicture.image(
            bytes: [UInt8](repeating: 9, count: 10 * 12 * 4), width: 10, height: 12)
        let short = ScrollPicture.image(
            bytes: [UInt8](repeating: 9, count: 20 * 8 * 4), width: 20, height: 8)

        #expect(area.cut(from: narrow) == nil)
        #expect(area.cut(from: short) == nil)
    }

    @Test("an area at the very edges of the picture is cut whole")
    func cutAtTheEdges() throws {
        let whole = try #require(
            ScrollSamplingArea(
                region: CGRect(x: 0, y: 0, width: 10, height: 6), in: small, scale: 2))
        let display = displayPicture()

        let cut = try #require(whole.cut(from: display))

        #expect(cut.width == 20)
        #expect(cut.height == 12)
        #expect(ScrollPicture.bytes(of: cut) == ScrollPicture.bytes(of: display))
    }
}
