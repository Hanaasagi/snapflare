import CoreGraphics
import Testing

@testable import SnapFlare

/// The regions of the automatic mosaic (F-103) as the renderer draws them: the screenshot under
/// an effect inside the box, and nothing changed outside it. The canvas and the export draw with
/// the same function, so this is what is on the screen and what is copied and saved.
@Suite("RendererRegion")
struct RendererRegionTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 120 × 60 points at `scale`, in four quadrants: red and green above, blue and yellow
    /// below. A strong block is 20 points, which divides the picture into 6 × 3 blocks, and the
    /// middle row of them is half above and half below the edge between the colors.
    private func quadrants(scale: CGFloat) -> Shot {
        let width = Int(120 * scale)
        let height = Int(60 * scale)
        let image = TestImages.drawn(width: width, height: height) { context in
            let colors: [(CGFloat, CGFloat, CGFloat)] = [
                (1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0),
            ]
            for (index, color) in colors.enumerated() {
                context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
                let x = index % 2 * (width / 2)
                let y = index / 2 * (height / 2)
                context.fill(CGRect(x: x, y: y, width: width / 2, height: height / 2))
            }
        }
        return Shot(image: image, scale: scale)
    }

    /// A white page of 120 × 60 points at scale 2.
    private func page() -> Shot {
        Shot(
            image: TestImages.flat(width: 240, height: 120, red: 1, green: 1, blue: 1), scale: 2)
    }

    /// From (20, 10) to (100, 50): 80 × 40 points, three block rows of the picture and four block
    /// columns of it, with the first and the last of the rows cut by the box.
    private func region(
        id: Annotation.ID = 1, effect: MosaicEffect = .pixelate, strength: MosaicStrength = .strong
    ) -> Annotation {
        Annotation(
            id: id, kind: .region, start: point(20, 10), end: point(100, 50),
            style: AnnotationStyle(effect: effect, strength: strength), isAuto: true)
    }

    /// A red arrow along the middle of the page, from (10, 30) to (110, 30).
    private var arrow: Annotation {
        Annotation(
            id: 2, kind: .arrow, start: point(10, 30), end: point(110, 30),
            style: AnnotationStyle(color: .red, width: .medium))
    }

    private func rendered(
        _ shot: Shot, _ annotations: [Annotation], mosaics: MosaicEffects? = nil
    ) throws -> RenderedImage {
        let result = try #require(
            Renderer.render(shot, annotations: annotations, mosaics: mosaics))
        return RenderedImage(result.image)
    }

    /// The average color of the block of `side` pixels at (`column`, `row`) of `image`.
    private func average(of image: RenderedImage, column: Int, row: Int, side: Int) -> [Double] {
        var sums = [0.0, 0.0, 0.0, 0.0]
        var count = 0.0
        for y in row * side..<min((row + 1) * side, image.height) {
            for x in column * side..<min((column + 1) * side, image.width) {
                let pixel = image.pixel(column: x, row: y)
                sums[0] += Double(pixel.red)
                sums[1] += Double(pixel.green)
                sums[2] += Double(pixel.blue)
                sums[3] += Double(pixel.alpha)
                count += 1
            }
        }
        return sums.map { $0 / count }
    }

    private func near(
        _ pixel: RenderedImage.Pixel, _ expected: [Double], by tolerance: Double
    ) -> Bool {
        abs(Double(pixel.red) - expected[0]) <= tolerance
            && abs(Double(pixel.green) - expected[1]) <= tolerance
            && abs(Double(pixel.blue) - expected[2]) <= tolerance
            && abs(Double(pixel.alpha) - expected[3]) <= tolerance
    }

    private func same(_ first: RenderedImage.Pixel, _ second: RenderedImage.Pixel) -> Bool {
        first.red == second.red && first.green == second.green && first.blue == second.blue
            && first.alpha == second.alpha
    }

    private func isArrowRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red >= 250 && pixel.green <= 70 && pixel.blue <= 60
    }

    // MARK: Inside and outside the box

    @Test(
        "inside the box every block is one color: the average of what is under it",
        arguments: [1, 2] as [CGFloat])
    func pixelBlocks(scale: CGFloat) throws {
        let original = quadrants(scale: scale)
        let before = RenderedImage(original.image)
        let after = try rendered(original, [region()])
        let side = Int(20 * scale)

        // The pixels at least two from the edge of the box, which has a soft edge.
        var firstOfEach: [[Int]: RenderedImage.Pixel] = [:]
        var wrongColors = 0
        var unevenBlocks = 0
        for row in Int(10 * scale) + 2..<Int(50 * scale) - 2 {
            for column in Int(20 * scale) + 2..<Int(100 * scale) - 2 {
                let block = [column / side, row / side]
                let pixel = after.pixel(column: column, row: row)
                let expected = average(of: before, column: block[0], row: block[1], side: side)
                if !near(pixel, expected, by: 4) { wrongColors += 1 }
                if let first = firstOfEach[block] {
                    if !same(pixel, first) { unevenBlocks += 1 }
                } else {
                    firstOfEach[block] = pixel
                }
            }
        }
        #expect(firstOfEach.count == 12)
        #expect(wrongColors == 0)
        #expect(unevenBlocks == 0)
    }

    @Test("outside the box every pixel is the one that was there")
    func outsideTheBox() throws {
        let original = quadrants(scale: 2)
        let before = RenderedImage(original.image)
        let after = try rendered(original, [region()])

        // The box is the pixels 40 to 200 across and 20 to 100 down.
        var checked = 0
        var changed = 0
        for row in 0..<after.height {
            for column in 0..<after.width {
                guard row < 18 || row > 102 || column < 38 || column > 202 else { continue }
                checked += 1
                if !same(
                    before.pixel(column: column, row: row), after.pixel(column: column, row: row))
                {
                    changed += 1
                }
            }
        }
        #expect(checked > 10_000)
        #expect(changed == 0)
    }

    @Test("a region is made from the style of its own: the effect and the strength")
    func ownStyle() throws {
        let original = quadrants(scale: 2)
        var asked: [[String]] = []
        let effects = MosaicEffects(
            shot: original,
            makePicture: { _, effect, strength, _ in
                asked.append([effect.rawValue, String(strength.percent)])
                return TestImages.flat(width: 2, height: 2, red: 0, green: 0, blue: 0)
            })
        _ = try rendered(original, [region(effect: .blur, strength: .weak)], mosaics: effects)
        #expect(asked == [["blur", "25"]])
    }

    // MARK: Above and below

    @Test("what is drawn after a region is on top of it, and sharp")
    func annotationsAboveAreSharp() throws {
        let after = try rendered(page(), [region(), arrow])
        // The middle of the arrow, inside the box.
        #expect(isArrowRed(after.pixel(column: 120, row: 60)))
    }

    @Test("what is drawn before a region is covered by it")
    func annotationsBelowAreCovered() throws {
        let after = try rendered(page(), [arrow, region()])
        #expect(!isArrowRed(after.pixel(column: 120, row: 60)))
        // The same arrow outside the box is still there.
        #expect(isArrowRed(after.pixel(column: 24, row: 60)))
    }

    @Test("where the screenshot is transparent the region replaces what is there, not lies on it")
    func transparentPixels() throws {
        // A transparent screenshot with a green rectangle on it, inside the box of the region.
        let clear = Shot(image: TestImages.drawn(width: 240, height: 120) { _ in }, scale: 2)
        let rectangle = Annotation(
            id: 3, kind: .rectangle, start: point(40, 20), end: point(60, 40),
            style: AnnotationStyle(color: .green, width: .thin, isFilled: true))
        let sharp = try rendered(clear, [rectangle])
        let covered = try rendered(clear, [rectangle, region()])

        // The middle of the rectangle is solid, and under the region it is the screenshot there
        // was: nothing. The region took the place of the rectangle.
        #expect(sharp.pixel(column: 100, row: 60).alpha == 255)
        #expect(covered.pixel(column: 100, row: 60).alpha <= 3)
    }

    // MARK: When the picture cannot be made

    @Test("a picture that cannot be made is a gray box with none of the screenshot in it")
    func failedPicture() throws {
        let original = quadrants(scale: 2)
        let effects = MosaicEffects(shot: original, makePicture: { _, _, _, _ in nil })
        let after = try rendered(original, [region()], mosaics: effects)

        var notGray = 0
        for row in 22..<98 {
            for column in 42..<198 {
                if !near(after.pixel(column: column, row: row), [128, 128, 128, 255], by: 2) {
                    notGray += 1
                }
            }
        }
        #expect(notGray == 0)
        // Outside it the screenshot is as it was: the top left is red.
        #expect(after.pixel(column: 5, row: 5).red >= 252)
    }

    // MARK: The canvas draws with the same function

    @Test("drawn into a context set up like the canvas, a region is the same as in the export")
    func canvasAndExportAgree() throws {
        let original = quadrants(scale: 1)
        let annotations = [region(), arrow]
        let exported = try rendered(original, annotations)

        // The canvas: the picture upright, then the turned-over points of the image on top.
        let context = try #require(
            CGContext(
                data: nil, width: 120, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(original.image, in: CGRect(x: 0, y: 0, width: 120, height: 60))
        context.translateBy(x: 0, y: 60)
        context.scaleBy(x: 1, y: -1)
        Renderer.draw(annotations, in: context, mosaics: MosaicEffects(shot: original))
        let drawn = RenderedImage(try #require(context.makeImage()))

        let whole = CGRect(x: 0, y: 0, width: 120, height: 60)
        #expect(drawn.differences(from: exported, in: whole, tolerance: 1) == 0)
        // And the region is in it, so this is not two pictures of nothing.
        let untouched = RenderedImage(original.image)
        #expect(drawn.differences(from: untouched, in: whole, tolerance: 20) > 500)
    }

    @Test("a region outside what is to be drawn costs no picture, and one inside makes it once")
    func outsideTheClipNothingIsMade() throws {
        let original = quadrants(scale: 1)
        var made = 0
        let effects = MosaicEffects(
            shot: original,
            makePicture: { _, _, _, _ in
                made += 1
                return TestImages.flat(width: 2, height: 2, red: 0, green: 0, blue: 0)
            })
        let context = try #require(
            CGContext(
                data: nil, width: 120, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: 60)
        context.scaleBy(x: 1, y: -1)

        // The corner at the top left: the box starts at (20, 10).
        context.saveGState()
        context.clip(to: CGRect(x: 0, y: 0, width: 10, height: 5))
        Renderer.draw([region()], in: context, mosaics: effects)
        context.restoreGState()
        #expect(made == 0)

        context.clip(to: CGRect(x: 0, y: 0, width: 60, height: 30))
        Renderer.draw([region()], in: context, mosaics: effects)
        Renderer.draw([region()], in: context, mosaics: effects)
        #expect(made == 1)
    }
}
