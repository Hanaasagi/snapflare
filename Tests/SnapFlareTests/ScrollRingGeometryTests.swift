import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("ScrollRingGeometry")
struct ScrollRingGeometryTests {
    private let region = CGRect(x: 100, y: 200, width: 300, height: 400)

    @Test("the window of the frame is the area and the room for the line round it")
    func windowFrame() {
        let frame = ScrollRingGeometry.windowFrame(for: region)

        #expect(frame.midX == region.midX && frame.midY == region.midY)
        #expect(frame.width == region.width + 2 * ScrollRingGeometry.reach)
        #expect(frame.height == region.height + 2 * ScrollRingGeometry.reach)
    }

    @Test("the line is outside the area, a gap away from it, so no picture of the area has it")
    func lineIsOutside() {
        let window = ScrollRingGeometry.windowFrame(for: region)
        let line = ScrollRingGeometry.lineRect(in: window.size).offsetBy(
            dx: window.minX, dy: window.minY)
        let half = ScrollRingGeometry.lineWidth / 2

        // The edge of the line that is nearest to the area.
        let inner = line.insetBy(dx: half, dy: half)
        #expect(inner == region.insetBy(dx: -ScrollRingGeometry.gap, dy: -ScrollRingGeometry.gap))
        #expect(ScrollRingGeometry.gap > 0)
    }

    @Test("the line and the room for its halo fit in the window, on every side")
    func lineFits() {
        let window = ScrollRingGeometry.windowFrame(for: region)
        let line = ScrollRingGeometry.lineRect(in: window.size)
        let half = ScrollRingGeometry.lineWidth / 2
        let outer = line.insetBy(dx: -half, dy: -half)

        #expect(outer.minX == ScrollRingGeometry.halo)
        #expect(outer.minY == ScrollRingGeometry.halo)
        #expect(window.width - outer.maxX == ScrollRingGeometry.halo)
        #expect(window.height - outer.maxY == ScrollRingGeometry.halo)
    }
}
