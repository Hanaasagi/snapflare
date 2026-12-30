import AppKit
import Testing

@testable import SnapFlare

/// The mark in the menu bar (F-022, `m11-6-menubar-mark`): our own drawing at 22 pt, a template,
/// with a dark variant whose thin lines are strengthened. What is checked here is that the asset
/// is there, configured as the menu bar wants it, and that the dark appearance really draws the
/// stronger variant. How it looks on the real menu bar is L4.
@MainActor
@Suite("MenuBarMark")
struct MenuBarMarkTests {
    /// Pixels to a point: the mark is drawn for 22 pt, so 2x is 44 px.
    private static let side = 44

    private func mark() throws -> NSImage {
        try #require(MenuBarStatusItem.mark())
    }

    /// How much of the square the drawing covers, drawn under one appearance.
    private func coverage(of image: NSImage, under name: NSAppearance.Name) throws -> Double {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Self.side, pixelsHigh: Self.side,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        let look = try #require(NSAppearance(named: name))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        look.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        }
        NSGraphicsContext.restoreGraphicsState()
        var ink = 0
        for y in 0..<Self.side {
            for x in 0..<Self.side {
                if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 { ink += 1 }
            }
        }
        return Double(ink) / Double(Self.side * Self.side)
    }

    @Test("the mark is there, a template, at its drawn 22 pt")
    func configured() throws {
        let image = try mark()
        #expect(MenuBarStatusItem.imageName == "SnapFlareMenuBar")
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 22, height: 22))
    }

    @Test("the asset carries both scales, for Retina and not")
    func scales() throws {
        let pixels = try mark().representations.map(\.pixelsWide)
        #expect(pixels.contains(22), "no 1x representation")
        #expect(pixels.contains(44), "no 2x representation")
    }

    @Test("both appearances draw a line drawing, and the dark one is the stronger variant")
    func darkIsStronger() throws {
        let image = try mark()
        let light = try coverage(of: image, under: .aqua)
        let dark = try coverage(of: image, under: .darkAqua)
        #expect(light > 0.02, "the light mark draws nothing")
        #expect(light < 0.6, "the light mark is a block, not a line drawing")
        #expect(dark > light, "the dark appearance did not draw the strengthened variant")
    }
}
