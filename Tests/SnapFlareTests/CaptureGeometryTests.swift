import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("CaptureGeometry")
struct CaptureGeometryTests {
    // AppKit coordinates: the origin is the bottom-left corner of the primary display, so a
    // display placed to the left of it has negative x.
    private let primary = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    private let left = DisplayInfo(
        id: 2, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080))

    @Test("picks the display that contains the point")
    func containingDisplay() {
        let displays = [primary, left]
        #expect(
            CaptureGeometry.display(containing: CGPoint(x: 700, y: 400), in: displays) == primary)
        #expect(CaptureGeometry.display(containing: CGPoint(x: -500, y: 300), in: displays) == left)
    }

    @Test("a point on the outer edge still belongs to the display it touches")
    func outerEdge() {
        // The top-right corner is exactly maxX / maxY, which CGRect.contains treats as outside.
        let corner = CGPoint(x: primary.frame.maxX, y: primary.frame.maxY)
        #expect(CaptureGeometry.display(containing: corner, in: [primary, left]) == primary)
    }

    @Test("a point in the gap between displays belongs to the nearer one")
    func gapBetweenDisplays() {
        let apart = DisplayInfo(id: 3, frame: CGRect(x: 1612, y: 0, width: 1000, height: 800))
        let nearPrimary = CGPoint(x: 1530, y: 400)
        let nearApart = CGPoint(x: 1600, y: 400)
        #expect(CaptureGeometry.display(containing: nearPrimary, in: [primary, apart]) == primary)
        #expect(CaptureGeometry.display(containing: nearApart, in: [primary, apart]) == apart)
    }

    @Test("there is no display to pick when the list is empty")
    func noDisplays() {
        #expect(CaptureGeometry.display(containing: .zero, in: []) == nil)
    }

    @Test(
        "converts a size in points to whole pixels",
        arguments: [
            (CGSize(width: 1470, height: 956), CGFloat(2), 2940, 1912),
            (CGSize(width: 1920, height: 1080), CGFloat(1), 1920, 1080),
            (CGSize(width: 1280, height: 720), CGFloat(1.5), 1920, 1080),
            (CGSize(width: 1512.4, height: 982.2), CGFloat(2), 3025, 1964),
        ])
    func pixelSize(points: CGSize, scale: CGFloat, width: Int, height: Int) {
        let size = CaptureGeometry.pixelSize(of: points, scale: scale)
        #expect(size.width == width)
        #expect(size.height == height)
    }
}
