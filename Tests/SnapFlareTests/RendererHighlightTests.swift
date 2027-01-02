import CoreGraphics
import Testing

@testable import SnapFlare

/// How the band of a highlighter is painted (M12.7, F-005): ink that colors what is under it
/// without hiding it, on a light page and on a dark window alike. The render is the export path;
/// the canvas draws with the same `Renderer.draw`, so what is saved is what is on the screen.
@Suite("RendererHighlight")
struct RendererHighlightTests {
    private let scale: CGFloat = 2
    private let size = CGSize(width: 400, height: 300)

    /// A page: a light document on top with a row of black writing, a dark window below with a row
    /// of light writing. In image points, y growing downward.
    private func page() -> CGImage {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
        // Rows of writing, in the same upside-down space as the halves above.
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 40, y: height - 108, width: width - 80, height: 28))
        context.setFillColor(
            CGColor(srgbRed: 230 / 255, green: 230 / 255, blue: 230 / 255, alpha: 1))
        context.fill(CGRect(x: 40, y: height - 408, width: width - 80, height: 28))
        return context.makeImage()!
    }

    private func shot() -> Shot { Shot(image: page(), scale: scale) }

    private func band(
        _ points: [(CGFloat, CGFloat)], id: Int = 1, width: HighlightWidth = .medium,
        color: AnnotationColor = .yellow
    ) -> Annotation {
        var style = AnnotationStyle(color: color)
        style.highlightWidth = width
        let mapped = points.map { CGPoint(x: $0.0, y: $0.1) }
        return Annotation(
            id: id, kind: .highlight, start: mapped[0], end: mapped[mapped.count - 1],
            points: mapped, style: style)
    }

    private func rendered(_ annotations: [Annotation]) throws -> RenderedImage {
        RenderedImage(try #require(Renderer.render(shot(), annotations: annotations)).image)
    }

    /// A pixel in image points, y growing downward.
    private func at(_ picture: RenderedImage, _ x: CGFloat, _ y: CGFloat) -> RenderedImage.Pixel {
        picture.pixel(column: Int(x * scale), row: Int(y * scale))
    }

    private let lightBand: [(CGFloat, CGFloat)] = [(20, 47), (380, 47)]
    private let darkBand: [(CGFloat, CGFloat)] = [(20, 197), (380, 197)]

    // MARK: The ink

    @Test("on a light page the band is colored and the writing under it stays dark")
    func lightPage() throws {
        let picture = try rendered([band(lightBand)])
        let paper = at(picture, 100, 38)
        #expect(paper.red > 240 && paper.green > 180 && paper.blue < 60, "\(paper)")
        #expect(at(picture, 100, 47).isDark, "the writing is still read")
        #expect(at(picture, 100, 20).isWhite, "outside the band the page is untouched")
    }

    @Test("on a dark window the band is seen and the writing under it stays light")
    func darkWindow() throws {
        let picture = try rendered([band(darkBand)])
        let inside = at(picture, 100, 189)
        let outside = at(picture, 100, 170)
        #expect(Int(inside.red) - Int(outside.red) > 20, "\(inside) against \(outside)")
        let words = at(picture, 100, 197)
        #expect(words.red > 200 && words.green > 150, "\(words)")
    }

    @Test("the ends are flat: just past the end the page is untouched")
    func flatEnds() throws {
        let picture = try rendered([band(lightBand)])
        #expect(at(picture, 385, 38).isWhite)
        #expect(at(picture, 15, 38).isWhite)
    }

    @Test("one band that crosses itself does not darken itself")
    func noSelfDarkening() throws {
        // Two segments of the same band cross at (250, 90). The whole loop is on the white paper,
        // below the row of writing, so the two samples have the same thing under them.
        let loop = band([(200, 70), (300, 110), (200, 110), (300, 70)])
        let picture = try rendered([loop])
        let crossing = at(picture, 250, 90)
        let single = at(picture, 210, 74)
        #expect(crossing.red == single.red && crossing.green == single.green)
        #expect(crossing.blue == single.blue)
    }

    @Test("two bands over the same row do darken where they overlap")
    func twoBands() throws {
        let one = try rendered([band(lightBand)])
        let two = try rendered([band(lightBand), band([(100, 47), (300, 47)], id: 2)])
        let single = at(one, 150, 38)
        let twice = at(two, 150, 38)
        #expect(twice.green < single.green, "\(twice) against \(single)")
    }

    // MARK: The screen and the saved picture

    /// What the canvas does: the screenshot in the bitmap, then image points with the origin at
    /// the top left, y downward, and the annotations drawn in them.
    private func drawn(
        _ annotations: [Annotation], clip: CGRect? = nil, over base: CGImage? = nil
    ) -> CGImage {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if let base { context.draw(base, in: whole) }
        context.saveGState()
        if let clip {
            // The clip is in image points; the bitmap's origin is at its bottom left.
            context.clip(
                to: CGRect(
                    x: clip.minX * scale, y: CGFloat(height) - clip.maxY * scale,
                    width: clip.width * scale, height: clip.height * scale))
        }
        context.interpolationQuality = .none
        context.draw(page(), in: whole)
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        Renderer.draw(annotations, in: context, mosaics: MosaicEffects(shot: shot()))
        context.restoreGState()
        return context.makeImage()!
    }

    @Test("what is saved is what the canvas draws")
    func exportMatchesTheCanvas() throws {
        let annotations = [band(lightBand), band(darkBand, id: 2)]
        let exported = try rendered(annotations)
        let canvas = RenderedImage(drawn(annotations))
        for point in [(100.0, 38.0), (100, 47), (100, 189), (100, 197), (100, 20)] {
            let a = at(exported, point.0, point.1)
            let b = at(canvas, point.0, point.1)
            #expect(a.red == b.red && a.green == b.green && a.blue == b.blue, "\(point)")
        }
    }

    @Test("repainting only the tail of a growing band is the same as repainting all of it")
    func partialRedraw() {
        let old = band([(20, 47), (200, 47)])
        let new = band([(20, 47), (200, 47), (380, 47)])
        let before = drawn([old])
        // The tail box of `AnnotationRedraw`: the last two points of the old band and the new
        // ones, with half the band to each side.
        let tail = CGRect(x: 190, y: 37, width: 200, height: 20)
        let partial = RenderedImage(drawn([new], clip: tail, over: before))
        let whole = RenderedImage(drawn([new]))
        for column in stride(from: 0, to: partial.width, by: 7) {
            for row in stride(from: 0, to: partial.height, by: 7) {
                let a = partial.pixel(column: column, row: row)
                let b = whole.pixel(column: column, row: row)
                #expect(
                    a.red == b.red && a.green == b.green && a.blue == b.blue,
                    "\(column),\(row): \(a) against \(b)")
            }
        }
    }
}
