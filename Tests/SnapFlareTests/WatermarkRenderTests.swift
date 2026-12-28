import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("Watermark render")
struct WatermarkRenderTests {
    private func shot() -> Shot {
        Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 1)
    }

    /// The center of the picture carries a whole watermark; its exact middle pixel can be an
    /// anti-aliased edge of a glyph, so look at a small room around the center.
    private func hasWhiteCenter(_ image: CGImage, at center: CGPoint = CGPoint(x: 100, y: 60))
        -> Bool
    {
        let pixels = RenderedImage(image)
        for dx in -3...3 {
            for dy in -3...3
            where pixels.pixel(column: Int(center.x) + dx, row: Int(center.y) + dy).isWhite {
                return true
            }
        }
        return false
    }

    @Test("a watermark alone is drawn even with no annotations")
    func watermarkOnly() throws {
        let source = shot()
        let watermark = WatermarkSettings(text: "X", color: .white, opacity: 100)
        let out = try #require(Renderer.render(source, annotations: [], watermark: watermark))
        #expect(hasWhiteCenter(out.image))
    }

    @Test("a watermark and annotations are both drawn, the watermark on top")
    func watermarkAndAnnotations() throws {
        let source = shot()
        let box = Annotation(
            id: 1, kind: .rectangle, start: CGPoint(x: 20, y: 20), end: CGPoint(x: 60, y: 60),
            style: AnnotationStyle(color: .green, isFilled: true))
        let watermark = WatermarkSettings(text: "X", color: .white, opacity: 100)
        let out = try #require(
            Renderer.render(source, annotations: [box], watermark: watermark))
        let pixels = RenderedImage(out.image)
        #expect(pixels.pixel(column: 40, row: 40).green > 150)
        #expect(hasWhiteCenter(out.image))
    }

    @Test("a cut from the middle of a picture is covered all over, not only at its top")
    func croppedCoverage() throws {
        let ctx = CGContext(
            data: nil, width: 1440, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 1440, height: 900))
        let source = Shot(image: ctx.makeImage()!, scale: 1)
        let watermark = WatermarkSettings(
            text: "abc", color: .white, opacity: 100, density: .dense)
        let out = try #require(
            Renderer.render(
                source, annotations: [], crop: CGRect(x: 100, y: 100, width: 702, height: 386),
                watermark: watermark))
        let pixels = RenderedImage(out.image)
        // A whole watermark at the center of the cut, and ink in the bottom band of it.
        #expect(hasWhiteCenter(out.image, at: CGPoint(x: 351, y: 193)))
        var bottom = false
        for x in 0..<702 where !bottom {
            for y in 346..<386 where pixels.pixel(column: x, row: y).isWhite {
                bottom = true
                break
            }
        }
        #expect(bottom)
    }

    @Test("an empty watermark leaves the pixels untouched")
    func emptyWatermark() throws {
        let source = shot()
        let watermark = WatermarkSettings(text: "   ", color: .white, opacity: 100)
        let out = try #require(Renderer.render(source, annotations: [], watermark: watermark))
        #expect(out.image === source.image)
    }
}
