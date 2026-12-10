import CoreGraphics
import Testing

@testable import SnapFlare

/// How spotlights are drawn (F-005, M10.1): one black layer over the whole picture, from the
/// place of the first spotlight up, with a rounded hole for each of them, and a white border for
/// each at its own place in the order. The pictures are 200 × 100 pixels of mid gray (127.5 of
/// 255), at one pixel to the point unless a test says otherwise, so a dim of 55 percent leaves
/// 57 and a hole leaves 128.
@Suite("RendererSpotlight")
struct RendererSpotlightTests {
    private func shot(scale: CGFloat = 1) -> Shot {
        let size = Int(200 * scale)
        return Shot(
            image: TestImages.flat(
                width: size, height: size / 2, red: 0.5, green: 0.5, blue: 0.5),
            scale: scale)
    }

    private func spotlight(
        id: Annotation.ID = 1, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat,
        dim: SpotlightDim = .medium
    ) -> Annotation {
        Annotation(
            id: id, kind: .spotlight, start: CGPoint(x: x1, y: y1), end: CGPoint(x: x2, y: y2),
            style: AnnotationStyle(dim: dim))
    }

    private func rectangle(
        id: Annotation.ID, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat
    ) -> Annotation {
        Annotation(
            id: id, kind: .rectangle, start: CGPoint(x: x1, y: y1), end: CGPoint(x: x2, y: y2),
            style: AnnotationStyle(color: .green, isFilled: true))
    }

    private func rendered(
        _ annotations: [Annotation], scale: CGFloat = 1
    ) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot(scale: scale), annotations: annotations))
        return RenderedImage(result.image)
    }

    /// What is left of the gray when `dim` darkens it.
    private func dimmed(_ dim: SpotlightDim) -> Double { 127.5 * (1 - dim.opacity) }

    /// Whether the pixel is the gray of the picture darkened by `dim`, give or take what 8 bits
    /// round off.
    private func isDimmed(
        _ picture: RenderedImage, _ column: Int, _ row: Int, by dim: SpotlightDim = .medium
    ) -> Bool {
        let pixel = picture.pixel(column: column, row: row)
        let wanted = dimmed(dim)
        return pixel.alpha == 255 && abs(Double(pixel.red) - wanted) <= 3
            && abs(Double(pixel.green) - wanted) <= 3 && abs(Double(pixel.blue) - wanted) <= 3
    }

    private func isUntouched(_ picture: RenderedImage, _ column: Int, _ row: Int) -> Bool {
        let pixel = picture.pixel(column: column, row: row)
        return pixel.alpha == 255 && abs(Int(pixel.red) - 128) <= 2
            && abs(Int(pixel.green) - 128) <= 2 && abs(Int(pixel.blue) - 128) <= 2
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    private func isGreenDimmed(_ pixel: RenderedImage.Pixel, by dim: SpotlightDim) -> Bool {
        let keep = 1 - dim.opacity
        return pixel.alpha == 255 && abs(Double(pixel.red) - 52 * keep) <= 3
            && abs(Double(pixel.green) - 199 * keep) <= 3
            && abs(Double(pixel.blue) - 89 * keep) <= 3
    }

    // MARK: One spotlight

    @Test("the picture outside a spotlight is darkened by its dim, and inside it is as it was")
    func dimOutsideAndLitInside() throws {
        for dim in SpotlightDim.allCases {
            let picture = try rendered([spotlight(50, 30, 150, 70, dim: dim)])
            #expect(isDimmed(picture, 20, 10, by: dim), "\(dim) outside")
            #expect(isDimmed(picture, 100, 90, by: dim), "\(dim) below")
            #expect(isDimmed(picture, 190, 50, by: dim), "\(dim) at the side")
            #expect(isUntouched(picture, 100, 50), "\(dim) inside")
            #expect(isUntouched(picture, 70, 40), "\(dim) inside, near a corner")
        }
    }

    @Test("the dim is stronger the higher the step: weak, medium and strong")
    func steps() throws {
        var levels: [UInt8] = []
        for dim in SpotlightDim.allCases {
            let picture = try rendered([spotlight(50, 30, 150, 70, dim: dim)])
            levels.append(picture.pixel(column: 10, row: 10).red)
        }
        #expect(levels[0] > levels[1] && levels[1] > levels[2], "\(levels)")
    }

    @Test("the hole has rounded corners, so the corner of the box is dark and the rest light")
    func roundedHole() throws {
        let picture = try rendered([spotlight(50, 30, 150, 70)])
        // The corner pixel of the box is outside the rounded hole, which has a radius of 6, and
        // too far from the arc for the border to touch it.
        #expect(isDimmed(picture, 50, 30))
        // Next to the corner, along the sides and inside, it is light.
        #expect(isUntouched(picture, 60, 36))
        #expect(isUntouched(picture, 56, 40))
        #expect(isUntouched(picture, 100, 31))
        #expect(isUntouched(picture, 51, 50))
    }

    @Test("the border is white, and is on both sides of the edge")
    func border() throws {
        let picture = try rendered([spotlight(50, 30, 150, 70)])
        // A point and a half wide, centered on the edge: it covers three quarters of the pixel
        // on each side of it, with nine tenths of white.
        let outside = picture.pixel(column: 49, row: 50)
        let inside = picture.pixel(column: 50, row: 50)
        #expect(outside.red > 150, "\(outside)")
        #expect(inside.red > 190, "\(inside)")
        // Two points from the edge it is the dimmed picture and the picture.
        #expect(isDimmed(picture, 46, 50))
        #expect(isUntouched(picture, 54, 50))
        // Along the top and bottom edges too.
        #expect(picture.pixel(column: 100, row: 29).red > 150)
        #expect(picture.pixel(column: 100, row: 69).red > 150)
    }

    @Test("a spotlight that covers the whole picture dims nothing")
    func wholePicture() throws {
        let picture = try rendered([spotlight(0, 0, 200, 100)])
        for (column, row) in [(100, 50), (20, 20), (180, 80), (100, 10), (10, 50)] {
            #expect(isUntouched(picture, column, row), "\(column) \(row)")
        }
    }

    @Test("the picture keeps its pixels, its density and its size")
    func format() throws {
        let original = shot(scale: 2)
        let result = try #require(
            Renderer.render(original, annotations: [spotlight(50, 30, 150, 70)]))
        #expect(result.image.width == 400 && result.image.height == 200)
        #expect(result.scale == 2)
        #expect(result.pointSize == original.pointSize)
    }

    @Test("on a screen of two pixels to the point the box is the same box of points")
    func twoPixelsToThePoint() throws {
        let picture = try rendered([spotlight(50, 30, 150, 70)], scale: 2)
        #expect(isDimmed(picture, 40, 20))
        #expect(isDimmed(picture, 380, 180))
        #expect(isUntouched(picture, 200, 100))
        #expect(isUntouched(picture, 140, 80))
        #expect(isDimmed(picture, 90, 100))
    }

    // MARK: Several

    @Test("several spotlights are one dim with several holes: each is lit and nothing else is")
    func severalHoles() throws {
        let picture = try rendered([
            spotlight(id: 1, 20, 20, 80, 60), spotlight(id: 2, 120, 30, 180, 80),
        ])
        #expect(isUntouched(picture, 50, 40))
        #expect(isUntouched(picture, 150, 55))
        // Dimmed once, and not once for each: the second one would leave it at a third.
        #expect(isDimmed(picture, 100, 10))
        #expect(isDimmed(picture, 100, 90))
        #expect(isDimmed(picture, 100, 50))
    }

    @Test("where spotlights overlap they are lit together, as one hole")
    func overlapping() throws {
        let picture = try rendered([
            spotlight(id: 1, 20, 20, 100, 70), spotlight(id: 2, 60, 40, 140, 90),
        ])
        #expect(isUntouched(picture, 30, 30))  // Only in the first.
        #expect(isUntouched(picture, 130, 80))  // Only in the second.
        #expect(isUntouched(picture, 80, 55))  // In both.
        #expect(isDimmed(picture, 170, 10))
        #expect(isDimmed(picture, 30, 85))
    }

    @Test("a spotlight inside another changes nothing but its own border")
    func nested() throws {
        let picture = try rendered([
            spotlight(id: 1, 20, 10, 180, 90), spotlight(id: 2, 80, 30, 120, 70),
        ])
        #expect(isUntouched(picture, 50, 50))
        #expect(isUntouched(picture, 100, 50))
        #expect(isDimmed(picture, 10, 50))
        // The inner border is drawn on the light picture.
        #expect(picture.pixel(column: 80, row: 50).red > 190)
    }

    @Test("the first spotlight in the order says how strong the dim is")
    func firstDimIsTheDim() throws {
        let strongFirst = try rendered([
            spotlight(id: 1, 20, 20, 60, 60, dim: .strong),
            spotlight(id: 2, 120, 20, 160, 60, dim: .weak),
        ])
        #expect(isDimmed(strongFirst, 100, 90, by: .strong))
        let weakFirst = try rendered([
            spotlight(id: 1, 20, 20, 60, 60, dim: .weak),
            spotlight(id: 2, 120, 20, 160, 60, dim: .strong),
        ])
        #expect(isDimmed(weakFirst, 100, 90, by: .weak))
    }

    // MARK: Order

    @Test("what is drawn before the first spotlight is dimmed, and what is drawn after it is not")
    func order() throws {
        let before = rectangle(id: 1, 10, 80, 40, 95)
        let after = rectangle(id: 3, 160, 80, 190, 95)
        let picture = try rendered([before, spotlight(id: 2, 70, 20, 130, 60), after])
        #expect(isGreenDimmed(picture.pixel(column: 25, row: 87), by: .medium))
        #expect(isGreen(picture.pixel(column: 175, row: 87)))
    }

    @Test("what is drawn before and inside a hole is not dimmed")
    func beforeAndInside() throws {
        let inside = rectangle(id: 1, 85, 30, 115, 50)
        let picture = try rendered([inside, spotlight(id: 2, 70, 20, 130, 60)])
        #expect(isGreen(picture.pixel(column: 100, row: 40)))
    }

    @Test("the dim is where the first spotlight is, so what comes between two is not dimmed")
    func between() throws {
        let between = rectangle(id: 2, 10, 80, 40, 95)
        let picture = try rendered([
            spotlight(id: 1, 70, 20, 100, 60), between, spotlight(id: 3, 110, 20, 140, 60),
        ])
        #expect(isGreen(picture.pixel(column: 25, row: 87)))
        #expect(isDimmed(picture, 100, 85))
    }

    @Test("a border is drawn at its own place in the order, over what comes before it")
    func borderOrder() throws {
        let covering = Annotation(
            id: 3, kind: .rectangle, start: CGPoint(x: 40, y: 20), end: CGPoint(x: 160, y: 80),
            style: AnnotationStyle(color: .black, isFilled: true))
        // Under a rectangle that covers it, the border is not to be seen; over it, it is.
        let under = try rendered([spotlight(id: 1, 60, 30, 140, 70), covering])
        #expect(under.pixel(column: 60, row: 50).isDark)
        let over = try rendered([covering, spotlight(id: 1, 60, 30, 140, 70)])
        #expect(over.pixel(column: 60, row: 50).red > 150)
    }

    // MARK: A part of the picture

    @Test("a part of the picture that is drawn alone is dimmed as it is in the whole")
    func clipped() throws {
        let screenshot = shot()
        let context = CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(screenshot.image, in: CGRect(x: 0, y: 0, width: 200, height: 100))
        context.translateBy(x: 0, y: 100)
        context.scaleBy(x: 1, y: -1)
        context.clip(to: CGRect(x: 0, y: 0, width: 80, height: 40))
        Renderer.draw(
            [spotlight(60, 20, 150, 70)], in: context, mosaics: MosaicEffects(shot: screenshot))
        let picture = RenderedImage(try #require(context.makeImage()))
        // In the part that was drawn: dim, and the hole where the spotlight is.
        #expect(isDimmed(picture, 20, 10))
        #expect(isUntouched(picture, 70, 30))
        // Out of it, as it was.
        #expect(isUntouched(picture, 20, 60))
        #expect(isUntouched(picture, 170, 10))
    }

    @Test("a spotlight that is outside the part that is drawn still dims it")
    func clippedAway() throws {
        let screenshot = shot()
        let context = CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(screenshot.image, in: CGRect(x: 0, y: 0, width: 200, height: 100))
        context.translateBy(x: 0, y: 100)
        context.scaleBy(x: 1, y: -1)
        context.clip(to: CGRect(x: 0, y: 0, width: 40, height: 20))
        Renderer.draw(
            [spotlight(120, 50, 190, 90)], in: context, mosaics: MosaicEffects(shot: screenshot))
        let picture = RenderedImage(try #require(context.makeImage()))
        #expect(isDimmed(picture, 10, 10))
        #expect(isUntouched(picture, 150, 70))
    }

    // MARK: Under a mosaic

    @Test("a mosaic over a spotlight is made of the picture as dimmed")
    func mosaicOfTheDimmedPicture() throws {
        let noisy = Shot(image: TestImages.noise(width: 200, height: 100), scale: 1)
        let stroke = Annotation(
            id: 2, kind: .mosaic, start: CGPoint(x: 20, y: 80), end: CGPoint(x: 60, y: 80),
            points: [CGPoint(x: 20, y: 80), CGPoint(x: 60, y: 80)],
            style: AnnotationStyle(width: .thick))
        func brightness(_ annotations: [Annotation]) throws -> Double {
            let result = try #require(Renderer.render(noisy, annotations: annotations))
            let picture = RenderedImage(result.image)
            var total = 0.0
            var count = 0.0
            for column in 25..<55 {
                for row in 75..<85 {
                    total += Double(picture.pixel(column: column, row: row).red)
                    count += 1
                }
            }
            return total / count
        }
        let plain = try brightness([stroke])
        let dimmedFirst = try brightness([
            spotlight(id: 1, 120, 10, 190, 50, dim: .strong), stroke,
        ])
        // Strong leaves a quarter of the light.
        #expect(dimmedFirst < plain * 0.4, "\(dimmedFirst) \(plain)")
    }
}
