import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

/// The four arrows that are the cursor of the select tool over an annotation (M10.7): the size,
/// the picture and the hot spot. What the system does with the cursor on the screen is for L4.
@MainActor
@Suite("MoveCursor")
struct MoveCursorTests {
    @Test("the picture is 24 points across, at two pixels to the point")
    func size() throws {
        let image = try #require(MoveCursor.image())
        #expect(image.width == 48)
        #expect(image.height == 48)
    }

    @Test("the picture is dark on the middle and on each of the four arrows, and clear elsewhere")
    func arrows() throws {
        let image = RenderedImage(try #require(MoveCursor.image()))
        // The middle, on the shaft 3 points out, and on the head 8 points out, each way.
        for (dx, dy) in [
            (0, 0), (6, 0), (-6, 0), (0, 6), (0, -6), (16, 0), (-16, 0), (0, 16), (0, -16),
        ] {
            let pixel = image.pixel(column: 24 + dx, row: 24 + dy)
            #expect(pixel.isDark, "(\(dx), \(dy)) is not dark")
        }
        // Between the arrows, and in the corners, nothing: the picture under it is in sight.
        for (dx, dy) in [(16, 16), (-16, 16), (16, -16), (-16, -16), (22, 22), (-22, -22)] {
            #expect(image.pixel(column: 24 + dx, row: 24 + dy).isEmpty, "(\(dx), \(dy)) is drawn")
        }
        #expect(image.pixel(column: 0, row: 0).isEmpty)
    }

    @Test("the arrows have a light edge, so that they are seen on a dark picture")
    func lightEdge() throws {
        let image = RenderedImage(try #require(MoveCursor.image()))
        // Next to the shaft, 1 point (2 pixels) beyond its half width, there is the light edge.
        let beside = image.pixel(column: 24 + 8, row: 24 - 4)
        #expect(beside.alpha > 200 && beside.red > 200 && beside.green > 200)
    }

    @Test("the hot spot is the middle of the image")
    func hotSpot() {
        let cursor = MoveCursor.cursor
        #expect(cursor.hotSpot == NSPoint(x: 12, y: 12))
        #expect(cursor.image.size == NSSize(width: 24, height: 24))
    }
}
