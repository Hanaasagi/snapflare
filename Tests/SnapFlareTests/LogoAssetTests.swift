import AppKit
import Testing

@testable import SnapFlare

/// The logo in the asset catalog (F-015). The drawing in `Resources/AppIcon/logo.png` is dark
/// lines on a transparent ground, which disappear on a dark window, so the catalog holds a second
/// picture of the same lines in a light color for the dark appearance
/// (`scripts/make-logo-assets.py`). How it looks is for the Previews (L3); what is checked here is
/// that the catalog has it, that it is drawn as it is and not as a template, that the lines are
/// dark in the light appearance and light in the dark one (which is what makes it legible on a
/// window of either), and that the two pictures are one drawing.
@MainActor
@Suite("LogoAsset")
struct LogoAssetTests {
    /// Pixels to a side of the square the logo is drawn in.
    private static let side = 128

    private func logo() throws -> NSImage {
        try #require(Bundle.snapflare.image(forResource: NSImage.Name("brand.logo")), "brand.logo")
    }

    /// The luminance and the alpha, 0 to 1, of each pixel of `image` drawn as large as `side`
    /// says under `appearance`, from the top left. The color of a pixel that is see-through is
    /// whatever the picture says, so a reader looks at the luminance of the opaque ones only.
    private func pixels(
        of image: NSImage, under appearance: NSAppearance.Name
    ) throws -> [(luminance: Double, alpha: Double)] {
        let side = Self.side
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        let drawing = try #require(NSAppearance(named: appearance))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        drawing.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        }
        NSGraphicsContext.restoreGraphicsState()
        var result: [(luminance: Double, alpha: Double)] = []
        for row in 0..<side {
            for column in 0..<side {
                let color = try #require(
                    rep.colorAt(x: column, y: row)?.usingColorSpace(.deviceRGB))
                let luminance =
                    0.2126 * Double(color.redComponent) + 0.7152 * Double(color.greenComponent)
                    + 0.0722 * Double(color.blueComponent)
                result.append((luminance, Double(color.alphaComponent)))
            }
        }
        return result
    }

    /// The mean luminance of the pixels that are drawn solid, which is the color of the lines.
    private func lineLuminance(_ drawn: [(luminance: Double, alpha: Double)]) -> Double {
        let lines = drawn.filter { $0.alpha > 0.9 }
        return lines.map(\.luminance).reduce(0, +) / Double(max(lines.count, 1))
    }

    @Test("the catalog has the logo, drawn as it is and not as a template")
    func catalogHasTheLogo() throws {
        let image = try logo()

        #expect(!image.isTemplate)
        #expect(image.size.width == image.size.height)
        #expect(image.size.width >= 256)
    }

    @Test("there are lines on a transparent ground, not a filled square")
    func linesOnATransparentGround() throws {
        let drawn = try pixels(of: try logo(), under: .aqua)

        let solid = drawn.filter { $0.alpha > 0.9 }.count
        let clear = drawn.filter { $0.alpha < 0.05 }.count
        #expect(solid > drawn.count / 50, "solid: \(solid)")
        #expect(clear > drawn.count / 2, "clear: \(clear)")
        #expect(drawn[0].alpha < 0.05, "the corner is not clear: \(drawn[0].alpha)")
    }

    @Test("in the light appearance the lines are dark, so they read on a light window")
    func linesAreDarkInTheLightAppearance() throws {
        let drawn = try pixels(of: try logo(), under: .aqua)

        #expect(lineLuminance(drawn) < 0.35, "\(lineLuminance(drawn))")
    }

    @Test("in the dark appearance the lines are light, so they read on a dark window")
    func linesAreLightInTheDarkAppearance() throws {
        let drawn = try pixels(of: try logo(), under: .darkAqua)

        #expect(lineLuminance(drawn) > 0.85, "\(lineLuminance(drawn))")
    }

    @Test("the two appearances draw one drawing: the same pixels are solid, the same are clear")
    func theSameDrawingInBothAppearances() throws {
        let light = try pixels(of: try logo(), under: .aqua)
        let dark = try pixels(of: try logo(), under: .darkAqua)

        let apart = zip(light, dark).filter { abs($0.alpha - $1.alpha) > 0.02 }.count
        #expect(apart == 0, "\(apart) pixels differ in transparency")
    }
}
