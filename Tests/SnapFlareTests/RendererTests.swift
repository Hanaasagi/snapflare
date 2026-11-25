import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("Renderer")
struct RendererTests {
    /// 200 × 120 pixels: the left half is red and the right half blue. At scale 2 that is
    /// 100 × 60 points, so a point is two pixels.
    private func shot(displayP3: Bool = false, scale: CGFloat = 2) -> Shot {
        Shot(image: TestImages.redBlue(width: 200, height: 120, displayP3: displayP3), scale: scale)
    }

    private func annotation(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint,
        color: AnnotationColor = .green, width: AnnotationWidth = .thin, filled: Bool = false
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: start, end: end,
            style: AnnotationStyle(color: color, width: width, isFilled: filled))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func rendered(_ shot: Shot, _ annotations: [Annotation]) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot, annotations: annotations))
        return RenderedImage(result.image)
    }

    // The sRGB colors of the palette, give or take what 8 bits and a color space round off.
    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    private func isBlueOfThePalette(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red <= 3 && abs(Int(pixel.green) - 122) <= 3
            && pixel.blue >= 252
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red >= 252 && pixel.green <= 3 && pixel.blue <= 3
    }

    private func isBlue(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red <= 3 && pixel.green <= 3 && pixel.blue >= 252
    }

    // MARK: The result

    @Test("with nothing drawn the screenshot is returned as it is")
    func nothingToDraw() throws {
        let original = shot()
        let result = try #require(Renderer.render(original, annotations: []))
        #expect(result.image === original.image)
        #expect(result.scale == original.scale)
    }

    @Test("the picture keeps its pixels, its density and its color space")
    func sameFormat() throws {
        for displayP3 in [false, true] {
            let original = shot(displayP3: displayP3)
            let result = try #require(
                Renderer.render(
                    original,
                    annotations: [annotation(.rectangle, from: point(20, 10), to: point(60, 40))]))
            #expect(result.image.width == 200)
            #expect(result.image.height == 120)
            #expect(result.scale == 2)
            #expect(result.pointSize == original.pointSize)
            let name = result.image.colorSpace?.name as String?
            let expected = (displayP3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB) as String
            #expect(name == expected)
        }
    }

    @Test("what is not under an annotation stays as it was, in a wide color space too")
    func untouchedPixels() throws {
        for displayP3 in [false, true] {
            let original = shot(displayP3: displayP3)
            let before = RenderedImage(original.image)
            let after = try rendered(
                original, [annotation(.rectangle, from: point(20, 10), to: point(60, 40))])
            for (column, row) in [(0, 0), (10, 100), (150, 100), (199, 119), (99, 60), (100, 60)] {
                let (was, now) = (
                    before.pixel(column: column, row: row), after.pixel(column: column, row: row)
                )
                #expect(was.red == now.red && was.green == now.green && was.blue == now.blue)
            }
            // And the color of the annotation is the color of the palette, in either space.
            #expect(isGreen(after.pixel(column: 40, row: 50)))
        }
    }

    @Test("a screenshot that is not in an RGB color space is drawn on in sRGB")
    func grayScreenshot() throws {
        // In a gray color space the annotations would come out gray.
        let gray = CGColorSpaceCreateDeviceGray()
        let context = try #require(
            CGContext(
                data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 60))
        let original = try #require(context.makeImage())

        let result = try #require(
            Renderer.render(
                Shot(image: original, scale: 1),
                annotations: [
                    annotation(.rectangle, from: point(20, 10), to: point(60, 40), filled: true)
                ]))
        #expect(result.image.width == 100)
        #expect(result.image.height == 60)
        #expect(result.scale == 1)
        #expect(result.image.colorSpace?.name as String? == CGColorSpace.sRGB as String)
        let before = RenderedImage(original)
        let after = RenderedImage(result.image)
        #expect(isGreen(after.pixel(column: 40, row: 25)))
        let (was, now) = (before.pixel(column: 80, row: 50), after.pixel(column: 80, row: 50))
        #expect(was.red == now.red && was.green == now.green && was.blue == now.blue)
    }

    // MARK: Shapes

    @Test("a filled rectangle covers its pixels and its outline, and no more")
    func filledRectangle() throws {
        // In points (20, 10) to (60, 40), so in pixels (40, 20) to (120, 80); the thin line is
        // 2 points, which is 4 pixels, 2 to each side of the edge.
        let image = try rendered(
            shot(),
            [annotation(.rectangle, from: point(20, 10), to: point(60, 40), filled: true)])
        #expect(isGreen(image.pixel(column: 80, row: 50)))  // the inside
        #expect(isGreen(image.pixel(column: 39, row: 50)))  // the outline, outside the edge
        #expect(isRed(image.pixel(column: 37, row: 50)))
        #expect(isGreen(image.pixel(column: 121, row: 50)))
        #expect(isBlue(image.pixel(column: 123, row: 50)))
        #expect(isGreen(image.pixel(column: 80, row: 19)))
        #expect(isRed(image.pixel(column: 50, row: 17)))
        #expect(isGreen(image.pixel(column: 80, row: 81)))
        #expect(isRed(image.pixel(column: 50, row: 83)))
    }

    @Test("a rectangle that is not filled is its outline only, as thick as the width says")
    func outlineRectangle() throws {
        // A thick line is 8 points, which is 16 pixels, 8 to each side of the edge at x = 40.
        let image = try rendered(
            shot(),
            [annotation(.rectangle, from: point(20, 10), to: point(60, 40), width: .thick)])
        #expect(isGreen(image.pixel(column: 40, row: 50)))
        #expect(isGreen(image.pixel(column: 33, row: 50)))
        #expect(isGreen(image.pixel(column: 47, row: 50)))
        #expect(isRed(image.pixel(column: 30, row: 50)))
        #expect(isRed(image.pixel(column: 50, row: 50)))
        // The inside is the screenshot.
        #expect(isRed(image.pixel(column: 80, row: 50)))
        #expect(isBlue(image.pixel(column: 110, row: 50)))
    }

    @Test("the top of the image is the top of the picture")
    func yPointsDown() throws {
        let image = try rendered(
            shot(),
            [annotation(.rectangle, from: point(0, 0), to: point(20, 10), filled: true)])
        #expect(isGreen(image.pixel(column: 10, row: 10)))
        #expect(isRed(image.pixel(column: 10, row: 100)))
        #expect(isRed(image.pixel(column: 10, row: 30)))
    }

    @Test("an ellipse is inside its box, and a filled one is solid")
    func ellipse() throws {
        let filled = try rendered(
            shot(), [annotation(.ellipse, from: point(20, 10), to: point(60, 40), filled: true)])
        #expect(isGreen(filled.pixel(column: 80, row: 50)))
        #expect(isGreen(filled.pixel(column: 115, row: 50)))
        #expect(isBlue(filled.pixel(column: 125, row: 50)))
        // The corner of its box is not the ellipse.
        #expect(isRed(filled.pixel(column: 44, row: 24)))

        let outline = try rendered(
            shot(), [annotation(.ellipse, from: point(20, 10), to: point(60, 40))])
        #expect(isRed(outline.pixel(column: 80, row: 50)))
        #expect(isGreen(outline.pixel(column: 120, row: 50)))
        #expect(isGreen(outline.pixel(column: 80, row: 20)))
    }

    @Test("an arrow is a line with a head, and the head is where the line is not")
    func arrow() throws {
        // From (10, 30) to (90, 30) points: (20, 60) to (180, 60) pixels. The medium line is
        // 8 pixels thick; the head is 22 points (44 pixels) long and 19.8 pixels to each side.
        let image = try rendered(
            shot(), [annotation(.arrow, from: point(10, 30), to: point(90, 30), width: .medium)])
        #expect(isGreen(image.pixel(column: 60, row: 60)))
        #expect(isGreen(image.pixel(column: 60, row: 63)))
        #expect(isRed(image.pixel(column: 60, row: 65)))
        // In the head, 10 off the line, where the line is only 4.
        #expect(isGreen(image.pixel(column: 150, row: 70)))
        #expect(isBlue(image.pixel(column: 150, row: 78)))
        // The tip is the end of the arrow: the line stops at the head and does not go through it,
        // where its round end would show a few pixels beyond the tip.
        #expect(isGreen(image.pixel(column: 170, row: 60)))
        #expect(isBlue(image.pixel(column: 182, row: 60)))
        #expect(isBlue(image.pixel(column: 185, row: 60)))
        #expect(isGreen(image.pixel(column: 17, row: 60)))
        #expect(isRed(image.pixel(column: 14, row: 60)))
    }

    // MARK: Width, color, order

    @Test(
        "a line is as many pixels thick as its width in points times the scale",
        arguments: [1, 2, 3] as [CGFloat])
    func thickness(scale: CGFloat) throws {
        // The thin line is 2 points. The arrow is level at y = 30 points, so its line is
        // centered on a pixel boundary and covers whole pixels.
        let image = try rendered(
            shot(scale: scale),
            [annotation(.arrow, from: point(5, 30), to: point(60, 30), width: .thin)])
        let runs = image.runs(inColumn: 20) { isGreen($0) }
        #expect(runs.count == 1)
        #expect(runs.first?.count == Int(2 * scale))
    }

    @Test("the last annotation is on top")
    func order() throws {
        let green = annotation(.rectangle, from: point(20, 10), to: point(60, 40), filled: true)
        var blue = annotation(.rectangle, from: point(40, 20), to: point(80, 50), filled: true)
        blue.style.color = .blue
        // The pixel (100, 60) is in both.
        let blueOnTop = try rendered(shot(), [green, blue])
        #expect(isBlueOfThePalette(blueOnTop.pixel(column: 100, row: 60)))
        let greenOnTop = try rendered(shot(), [blue, green])
        #expect(isGreen(greenOnTop.pixel(column: 100, row: 60)))
    }

    @Test("every color of the palette is drawn as itself")
    func palette() throws {
        for color in AnnotationColor.allCases {
            let image = try rendered(
                shot(),
                [
                    annotation(
                        .rectangle, from: point(20, 10), to: point(60, 40), color: color,
                        filled: true)
                ])
            let pixel = image.pixel(column: 80, row: 50)
            let rgb = color.rgb
            #expect(pixel.alpha == 255)
            #expect(abs(Int(pixel.red) - Int((rgb.red * 255).rounded())) <= 3, "\(color)")
            #expect(abs(Int(pixel.green) - Int((rgb.green * 255).rounded())) <= 3, "\(color)")
            #expect(abs(Int(pixel.blue) - Int((rgb.blue * 255).rounded())) <= 3, "\(color)")
        }
    }

    // MARK: The canvas draws with the same function

    @Test("drawing into a context set up in image points puts the shape where the points say")
    func drawIntoAContext() throws {
        // 100 × 60 points at one pixel a point, flipped like a view is.
        let context = try #require(
            CGContext(
                data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: 60)
        context.scaleBy(x: 1, y: -1)
        let screenshot = Shot(image: TestImages.redBlue(width: 100, height: 60), scale: 1)
        Renderer.draw(
            [annotation(.rectangle, from: point(0, 0), to: point(20, 10), filled: true)],
            in: context, mosaics: MosaicEffects(shot: screenshot))
        let image = RenderedImage(try #require(context.makeImage()))
        #expect(isGreen(image.pixel(column: 10, row: 5)))
        #expect(image.pixel(column: 10, row: 55).isEmpty)
    }
}
