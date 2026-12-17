import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("RendererMosaic")
struct RendererMosaicTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 120 × 60 points at `scale`, in four quadrants: red and green above, blue and yellow
    /// below. The middle of the picture is where the four meet, so nothing in it is the same
    /// the other way up or the other way round. A medium block is 12 points, which divides the
    /// picture into 10 × 5 blocks, and the middle row of them is half above and half below.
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

    /// 240 × 120 pixels at scale 2, red up to the pixel 100 and blue from there on: the edge is
    /// in the middle of a block of 40 pixels (the pixels 80 to 119).
    private func split() -> Shot {
        let image = TestImages.drawn(width: 240, height: 120) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 120))
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 100, y: 0, width: 140, height: 120))
        }
        return Shot(image: image, scale: 2)
    }

    private func mosaic(
        id: Annotation.ID = 1, _ points: [CGPoint], effect: MosaicEffect = .pixelate,
        strength: MosaicStrength = .medium, width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: id, kind: .mosaic, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points,
            style: AnnotationStyle(width: width, effect: effect, strength: strength))
    }

    private func arrow(id: Annotation.ID, color: AnnotationColor = .red) -> Annotation {
        Annotation(
            id: id, kind: .arrow, start: point(10, 30), end: point(110, 30),
            style: AnnotationStyle(color: color, width: .medium))
    }

    /// A level stroke through the middle of the picture, from (30, 30) to (70, 30): 28 points
    /// wide, so it reaches from y = 16 to y = 44, with round ends at x = 16 and x = 84.
    private var across: [CGPoint] { [point(30, 30), point(50, 30), point(70, 30)] }

    /// A level stroke near the top, from (30, 10) to (70, 10): a thin brush, 16 points wide,
    /// which is 32 pixels at scale 2, from the pixel 4 to the pixel 36.
    private var along: [CGPoint] { [point(30, 10), point(50, 10), point(70, 10)] }

    /// The pixels well inside `across`, at least two from its edge.
    private func inside(scale: CGFloat) -> (columns: Range<Int>, rows: Range<Int>) {
        (Int(30 * scale) + 2..<Int(70 * scale) - 2, Int(16 * scale) + 2..<Int(44 * scale) - 2)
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

    // MARK: What is outside the stroke

    @Test("outside the stroke every pixel is the one that is under the mosaic")
    func outsideTheStroke() throws {
        let original = quadrants(scale: 2)
        let before = RenderedImage(original.image)
        let after = try rendered(original, [mosaic(across)])

        // The stroke is 56 pixels wide, from the pixel 32 to the pixel 88, with round ends
        // reaching the pixels 32 and 168; a margin of 2 pixels is left for its soft edge.
        var checked = 0
        var changed = 0
        for row in 0..<after.height {
            for column in 0..<after.width {
                guard row < 30 || row > 90 || column < 30 || column > 170 else { continue }
                checked += 1
                let (was, now) = (
                    before.pixel(column: column, row: row), after.pixel(column: column, row: row)
                )
                if !same(was, now) { changed += 1 }
            }
        }
        #expect(checked > 10_000)
        #expect(changed == 0)
    }

    @Test("moving the stroke does not move the blocks: they are the picture's, not the stroke's")
    func blocksStayWhereTheyAre() throws {
        let original = quadrants(scale: 2)
        let first = try rendered(original, [mosaic(across)])
        let moved = try rendered(original, [mosaic(across.map { point($0.x + 8, $0.y) })])
        // The pixels that both strokes cover, well inside.
        var differing = 0
        for row in 34..<86 {
            for column in 78..<138 {
                if !same(
                    first.pixel(column: column, row: row), moved.pixel(column: column, row: row))
                {
                    differing += 1
                }
            }
        }
        #expect(differing == 0)
    }

    // MARK: Pixels

    @Test(
        "under a stroke of pixels every block is one color: the average of what is under it",
        arguments: [1, 2] as [CGFloat])
    func pixelBlocks(scale: CGFloat) throws {
        let original = quadrants(scale: scale)
        let before = RenderedImage(original.image)
        let after = try rendered(original, [mosaic(across)])
        let side = Int(12 * scale)
        let area = inside(scale: scale)

        var firstOfEach: [[Int]: RenderedImage.Pixel] = [:]
        var wrongColors = 0
        var unevenBlocks = 0
        for row in area.rows {
            for column in area.columns {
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
        #expect(firstOfEach.count >= 12)
        #expect(wrongColors == 0)
        #expect(unevenBlocks == 0)
    }

    @Test("a stronger mosaic of pixels has bigger blocks: 16, 24 and 40 pixels at scale 2")
    func blockSizes() throws {
        // A gradient from black to white, so that no two blocks next to each other are alike.
        let gradient = TestImages.drawn(width: 240, height: 120) { context in
            for x in 0..<240 {
                context.setFillColor(gray: CGFloat(x) / 239, alpha: 1)
                context.fill(CGRect(x: x, y: 0, width: 1, height: 120))
            }
        }
        let original = Shot(image: gradient, scale: 2)
        for (strength, side) in zip(MosaicStrength.presets, [16, 24, 40]) {
            let after = try rendered(original, [mosaic(across, strength: strength)])
            // The run of pixels that are one color round the pixel 90, in the middle of the stroke.
            let color = after.pixel(column: 90, row: 60).red
            let runs = after.runs(inRow: 60) { $0.red == color }
            let run = try #require(runs.first { $0.contains(90) })
            #expect(run.count == side, "\(strength)")
            #expect(run.lowerBound % side == 0, "\(strength)")
        }
    }

    @Test("a strength between the presets has blocks between theirs: 90 percent is 24 points")
    func blockSizeBetweenThePresets() throws {
        let gradient = TestImages.drawn(width: 240, height: 120) { context in
            for x in 0..<240 {
                context.setFillColor(gray: CGFloat(x) / 239, alpha: 1)
                context.fill(CGRect(x: x, y: 0, width: 1, height: 120))
            }
        }
        let original = Shot(image: gradient, scale: 2)
        // On the straight line from 20 points at 80 percent to 28 at 100: 24 points at 90, which
        // is 48 pixels at scale 2, and the 240 of the picture are five of them.
        let after = try rendered(
            original, [mosaic(across, strength: MosaicStrength(percent: 90))])
        let color = after.pixel(column: 90, row: 60).red
        let run = try #require(
            after.runs(inRow: 60) { $0.red == color }.first { $0.contains(90) })
        #expect(run.count == 48)
        #expect(run.lowerBound % 48 == 0)
    }

    // MARK: What is under it comes with it

    @Test("the annotations under a mosaic are made into blocks with the rest of the picture")
    func annotationsBelowAreBlocks() throws {
        let page = page()
        let blocks = try rendered(page, [arrow(id: 1), mosaic(id: 2, across)])
        let sharp = try rendered(page, [arrow(id: 1)])
        let area = inside(scale: 2)

        // The arrow is a line of 8 pixels in a block of 24, so where it was there is a block
        // that is a third of the way to red: 255, 190, 186, which is the color of the page and of
        // the arrow weighted 16 to 8.
        let middle = blocks.pixel(column: 100, row: 60)
        #expect(abs(Int(middle.red) - 255) <= 4)
        #expect(abs(Int(middle.green) - 190) <= 6)
        #expect(abs(Int(middle.blue) - 186) <= 6)
        // None of the pure red of the arrow is left in the stroke, though it is there without it.
        var redInTheStroke = 0
        var redWithoutIt = 0
        for row in area.rows {
            for column in area.columns {
                if isArrowRed(blocks.pixel(column: column, row: row)) { redInTheStroke += 1 }
                if isArrowRed(sharp.pixel(column: column, row: row)) { redWithoutIt += 1 }
            }
        }
        #expect(redWithoutIt > 100)
        #expect(redInTheStroke == 0)
        // Outside the stroke the arrow is as sharp as it was.
        #expect(isArrowRed(blocks.pixel(column: 172, row: 60)))
        #expect(isArrowRed(sharp.pixel(column: 172, row: 60)))
    }

    @Test("what is drawn after a mosaic is on top of it, and sharp")
    func annotationsAboveAreSharp() throws {
        let image = try rendered(page(), [mosaic(id: 1, across), arrow(id: 2)])
        let pixel = image.pixel(column: 100, row: 60)
        #expect(isArrowRed(pixel))
        // And the mosaic did not change for it: the page is white, and so are its blocks.
        let white = image.pixel(column: 100, row: 40)
        #expect(white.red >= 253 && white.green >= 253 && white.blue >= 253)
    }

    // MARK: Blur

    @Test(
        "under a stroke of blur the picture is the small picture, drawn big again",
        arguments: [1, 2] as [CGFloat])
    func blurIsTheSmallPictureEnlarged(scale: CGFloat) throws {
        let original = quadrants(scale: scale)
        let small = try #require(
            MosaicPicture.make(from: original.image, effect: .blur, strength: .medium, scale: scale)
        )
        // What the stroke should show: the small picture over the whole image, smoothly.
        let (width, height) = (original.image.width, original.image.height)
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .high
        context.draw(small, in: CGRect(x: 0, y: 0, width: width, height: height))
        let expected = RenderedImage(try #require(context.makeImage()))

        let after = try rendered(original, [mosaic(across, effect: .blur)])
        let area = inside(scale: scale)
        var wrong = 0
        for row in area.rows {
            for column in area.columns {
                let (pixel, wanted) = (
                    after.pixel(column: column, row: row), expected.pixel(column: column, row: row)
                )
                let off = [
                    Int(pixel.red) - Int(wanted.red), Int(pixel.green) - Int(wanted.green),
                    Int(pixel.blue) - Int(wanted.blue), Int(pixel.alpha) - Int(wanted.alpha),
                ]
                if off.contains(where: { abs($0) > 2 }) { wrong += 1 }
            }
        }
        #expect(wrong == 0)

        // It is a blur: where the four quadrants meet the colors run into one another.
        let middle = after.pixel(column: Int(60 * scale), row: Int(30 * scale))
        #expect(abs(Int(middle.red) - 128) < 30)
        #expect(abs(Int(middle.green) - 128) < 30)
        #expect(abs(Int(middle.blue) - 64) < 30)
    }

    // MARK: Mosaics over mosaics

    @Test("a mosaic over a mosaic works on what the first left, not on the screenshot")
    func mosaicOverMosaic() throws {
        let original = split()
        // Strong blocks are 40 pixels, so the edge at the pixel 100 is in the middle of the block
        // 80 to 119, which is purple. Weak blocks are 16 pixels: the block 80 to 95 is red.
        let strong = mosaic(id: 1, along, strength: .strong, width: .thin)
        let weak = mosaic(id: 2, along, strength: .weak, width: .thin)

        let first = try rendered(original, [strong])
        let purple = first.pixel(column: 90, row: 20)
        #expect(abs(Int(purple.red) - 128) <= 6 && abs(Int(purple.blue) - 128) <= 6)
        #expect(purple.green <= 3)

        // The weak mosaic on its own would find the red there.
        let alone = try rendered(original, [weak]).pixel(column: 90, row: 20)
        #expect(alone.red >= 250 && alone.blue <= 3)

        // Over the strong one it finds the purple, which the strong one left there.
        let both = try rendered(original, [strong, weak]).pixel(column: 90, row: 20)
        #expect(abs(Int(both.red) - 128) <= 6 && abs(Int(both.blue) - 128) <= 6)
        #expect(both.green <= 3)
    }

    @Test("where two mosaics overlap the one that was drawn last shows")
    func laterMosaicIsOnTop() throws {
        let original = split()
        let weak = mosaic(id: 1, along, strength: .weak, width: .thin)
        let strong = mosaic(id: 2, along, strength: .strong, width: .thin)

        // The pixel 104: the weak block 96 to 111 is a quarter red, and the strong block
        // 80 to 119 is half and half.
        let weakAlone = try rendered(original, [weak]).pixel(column: 104, row: 20)
        #expect(abs(Int(weakAlone.red) - 64) <= 6 && abs(Int(weakAlone.blue) - 191) <= 6)

        let strongOnTop = try rendered(original, [weak, strong]).pixel(column: 104, row: 20)
        #expect(abs(Int(strongOnTop.red) - 128) <= 6 && abs(Int(strongOnTop.blue) - 128) <= 6)
    }

    // MARK: Strokes

    @Test("a stroke that crosses itself leaves no hole where the two parts overlap")
    func crossingStroke() throws {
        // A bow tie: its two long parts cross at (70, 25). There the original is pure green, and
        // the block is a mixture of green and yellow.
        let tie = mosaic([point(40, 10), point(100, 40), point(40, 40), point(100, 10)])
        let original = quadrants(scale: 1)
        let image = try rendered(original, [tie])
        let pixel = image.pixel(column: 70, row: 25)
        #expect(pixel.red > 100 && pixel.red < 160)
        #expect(pixel.green >= 250 && pixel.blue <= 3)
    }

    // MARK: Transparency

    @Test("where the screenshot is transparent the mosaic replaces what is there, not lies on it")
    func transparentPixels() throws {
        // A transparent screenshot with a green rectangle on it, which covers the left part of
        // the block of the pixels 72 to 95 across and 24 to 47 down, and a little more with its
        // outline: the pixels 72 to 85 are the 14 of 24 that it covers.
        let clear = Shot(image: TestImages.drawn(width: 240, height: 120) { _ in }, scale: 2)
        let rectangle = Annotation(
            id: 1, kind: .rectangle, start: point(36, 12), end: point(42, 24),
            style: AnnotationStyle(color: .green, width: .thin, isFilled: true))
        let sharp = try rendered(clear, [rectangle])
        let blocks = try rendered(clear, [rectangle, mosaic(id: 2, across)])

        #expect(sharp.pixel(column: 80, row: 40).alpha == 255)
        // Under the mosaic that block is partly transparent, as the average of the rectangle
        // and what is round it, and not solid: the picture took the place of the rectangle.
        let pixel = blocks.pixel(column: 80, row: 40)
        #expect(abs(Int(pixel.alpha) - 149) <= 10)
        #expect(abs(Int(blocks.pixel(column: 90, row: 40).alpha) - Int(pixel.alpha)) <= 1)
        // A block that nothing covers stays transparent.
        #expect(blocks.pixel(column: 110, row: 40).alpha <= 3)
        #expect(blocks.pixel(column: 120, row: 70).alpha <= 3)
    }

    // MARK: When the picture cannot be made

    @Test(
        "a picture that cannot be made is a gray stroke with none of the screenshot in it",
        arguments: MosaicEffect.allCases)
    func failedPicture(effect: MosaicEffect) throws {
        let original = quadrants(scale: 2)
        let effects = MosaicEffects(shot: original, makePicture: { _, _, _, _ in nil })
        let after = try rendered(original, [mosaic(across, effect: effect)], mosaics: effects)

        let area = inside(scale: 2)
        var notGray = 0
        for row in area.rows {
            for column in area.columns {
                let pixel = after.pixel(column: column, row: row)
                if !near(pixel, [128, 128, 128, 255], by: 2) { notGray += 1 }
            }
        }
        #expect(notGray == 0)
        // Outside it the screenshot is as it was: the top left is red.
        #expect(after.pixel(column: 5, row: 5).red >= 252)
    }

    // MARK: The canvas draws with the same function

    @Test("drawn into a context set up like the canvas, a mosaic is the same as in the export")
    func canvasAndExportAgree() throws {
        let original = quadrants(scale: 1)
        let annotations = [arrow(id: 1), mosaic(id: 2, across, effect: .blur)]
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
        // And the mosaic is in it, so this is not two pictures of nothing.
        let untouched = RenderedImage(original.image)
        #expect(drawn.differences(from: untouched, in: whole, tolerance: 20) > 500)
    }
}
