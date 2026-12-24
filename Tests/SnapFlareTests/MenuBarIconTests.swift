import AppKit
import Testing

@testable import SnapFlare

/// The pictures beside the items of the menu bar's menu (F-022): seven drawings of its own. How they look is for the Previews (L3) and the real screen
/// (L4); what is checked here is that each is there, is a template, and has something drawn.
@MainActor
@Suite("MenuBarIcon")
struct MenuBarIconTests {
    /// Pixels to a unit of the drawing, which is 24 units wide and high.
    private static let scale = 4

    private func picture(_ name: String) throws -> NSImage {
        try #require(Bundle.snapflare.image(forResource: NSImage.Name(name)), "\(name)")
    }

    /// How much of the square the drawing covers, from nothing to all of it.
    private func coverage(of image: NSImage) throws -> Double {
        let side = 24 * Self.scale
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        var ink = 0
        for y in 0..<side {
            for x in 0..<side {
                if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 { ink += 1 }
            }
        }
        return Double(ink) / Double(side * side)
    }

    @Test("every item of the menu has a picture, and it is a template")
    func pictures() throws {
        for action in MenuBarAction.allCases {
            let image = try picture(action.icon)
            #expect(image.isTemplate, "\(action.icon)")
        }
    }

    @Test("each drawing has something in it, and is not a solid block")
    func drawn() throws {
        for action in MenuBarAction.allCases {
            let share = try coverage(of: try picture(action.icon))
            #expect(share > 0.02, "\(action.icon) draws nothing")
            #expect(share < 0.6, "\(action.icon) is a block, not a line drawing")
        }
    }

    @Test("capture has a picture of its own; the crop of the editor's bar is left alone")
    func captureIsNotTheCrop() throws {
        #expect(MenuBarAction.capture.icon == "menu.capture")
        #expect(MenuBarAction.capture.icon != "tool.crop")
        // The editor's crop is still there, unchanged, for the tool that means crop.
        #expect(try picture("tool.crop").isTemplate)
    }
}
