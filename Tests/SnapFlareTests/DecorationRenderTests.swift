import CoreGraphics
import Testing

@testable import SnapFlare

/// The picture that Copy and Save make with a decoration (F-005, M10.3, ADR-040), looked at pixel
/// by pixel on synthetic screenshots: how large it is, what is in the margin, that the picture is
/// the same pixels as it was, that the corners and the annotations are cut. How it looks is for
/// the Previews (L3).
@Suite("DecorationRender")
struct DecorationRenderTests {
    /// 100 × 60 pixels: the left half red, the right half blue.
    private func shot(scale: CGFloat = 1, displayP3: Bool = false) -> Shot {
        Shot(image: TestImages.redBlue(width: 100, height: 60, displayP3: displayP3), scale: scale)
    }

    /// A style with no corners and no shadow, so that the margin is the background and nothing
    /// else.
    private func plain(
        _ background: DecorationBackground, margin: Int = 20
    ) -> Decoration {
        Decoration(
            style: DecorationStyle(
                background: background, margin: margin, cornerRadius: 0, shadow: 0),
            wallpaper: nil)
    }

    private func render(
        _ shot: Shot, _ decoration: Decoration?, annotations: [Annotation] = [],
        crop: CGRect? = nil
    ) throws -> Shot {
        try #require(
            Renderer.render(shot, annotations: annotations, crop: crop, decoration: decoration))
    }

    private func pixel(_ result: Shot, _ column: Int, _ row: Int) -> RenderedImage.Pixel {
        RenderedImage(result.image).pixel(column: column, row: row)
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red == 255 && pixel.green == 0 && pixel.blue == 0
    }

    private func isBlue(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red == 0 && pixel.green == 0 && pixel.blue == 255
    }

    private func isNear(
        _ pixel: RenderedImage.Pixel, _ red: Int, _ green: Int, _ blue: Int, within: Int = 6
    ) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - red) <= within
            && abs(Int(pixel.green) - green) <= within && abs(Int(pixel.blue) - blue) <= within
    }

    // MARK: Size

    @Test("the image is the picture with the margin on every side, and the density is kept")
    func size() throws {
        let result = try render(shot(), plain(.transparent))
        #expect(result.image.width == 140 && result.image.height == 100)
        #expect(result.scale == 1)
    }

    @Test(
        "a Retina screenshot has the margin in points, which is twice as many pixels, and stays Retina"
    )
    func retinaSize() throws {
        let retina = Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 2)
        let result = try render(retina, plain(.transparent, margin: 20))
        #expect(result.image.width == 280 && result.image.height == 200)
        #expect(result.scale == 2)
    }

    @Test("a crop is the picture that is decorated: the margin goes round the part that is kept")
    func cropSize() throws {
        let result = try render(
            shot(), plain(.transparent), crop: CGRect(x: 30, y: 10, width: 40, height: 30))
        #expect(result.image.width == 80 && result.image.height == 70)
        // The part kept is red up to the 50th column of the screenshot and blue after it.
        #expect(isRed(pixel(result, 20 + 5, 20 + 5)))
        #expect(isRed(pixel(result, 20 + 19, 20 + 15)))
        #expect(isBlue(pixel(result, 20 + 20, 20 + 15)))
        #expect(isBlue(pixel(result, 20 + 39, 20 + 29)))
    }

    @Test("with no margin the image is the picture, with the corners cut")
    func noMargin() throws {
        let decoration = Decoration(
            style: DecorationStyle(background: .transparent, margin: 0, cornerRadius: 0, shadow: 0),
            wallpaper: nil)
        let result = try render(shot(), decoration)
        #expect(result.image.width == 100 && result.image.height == 60)
        #expect(isRed(pixel(result, 0, 0)))
        #expect(isBlue(pixel(result, 99, 59)))
    }

    @Test("no part of the screenshot is no picture, with a decoration as without")
    func nothingToRender() {
        #expect(
            Renderer.render(
                shot(), annotations: [], crop: CGRect(x: 500, y: 500, width: 10, height: 10),
                decoration: plain(.transparent)) == nil)
    }

    // MARK: The picture

    @Test("the picture is the same pixels, not resampled, whatever is behind it")
    func pictureIsExact() throws {
        let original = RenderedImage(shot().image)
        for background in [
            DecorationBackground.transparent, .solid(.white), .gradient(.rose),
            .custom(DecorationColor(120, 40, 140)),
        ] {
            let result = RenderedImage(try render(shot(), plain(background)).image)
            var wrong = 0
            for row in 0..<60 {
                for column in 0..<100 {
                    let before = original.pixel(column: column, row: row)
                    let after = result.pixel(column: column + 20, row: row + 20)
                    if before.red != after.red || before.green != after.green
                        || before.blue != after.blue || after.alpha != 255
                    {
                        wrong += 1
                    }
                }
            }
            #expect(wrong == 0, "\(background): \(wrong) pixels differ")
        }
    }

    @Test("a Retina picture is not resampled either: its pixels are where the margin puts them")
    func retinaPictureIsExact() throws {
        let retina = Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 2)
        let result = try render(retina, plain(.solid(.white), margin: 10))
        // 10 points are 20 pixels.
        #expect(isRed(pixel(result, 20, 20)))
        #expect(isRed(pixel(result, 20 + 99, 20 + 119)))
        #expect(isBlue(pixel(result, 20 + 100, 20)))
        #expect(isBlue(pixel(result, 20 + 199, 20 + 119)))
        #expect(isNear(pixel(result, 19, 19), 255, 255, 255, within: 0))
        #expect(isNear(pixel(result, 20 + 200, 20 + 120), 255, 255, 255, within: 0))
    }

    @Test("a screenshot in Display P3 is decorated in Display P3")
    func colorSpaceIsKept() throws {
        let result = try render(shot(displayP3: true), plain(.solid(.white)))
        #expect(result.image.colorSpace?.name == CGColorSpace.displayP3)
    }

    // MARK: The background

    @Test("with nothing behind it the margin is transparent, all of it")
    func transparentMargin() throws {
        let result = RenderedImage(try render(shot(), plain(.transparent)).image)
        for (column, row) in [(0, 0), (139, 0), (0, 99), (139, 99), (70, 10), (10, 50), (130, 90)] {
            #expect(result.pixel(column: column, row: row).alpha == 0, "\(column), \(row)")
        }
    }

    @Test("a plain color fills the margin, and the whole image is opaque")
    func solidMargin() throws {
        let decoration = plain(.solid(.charcoal))
        let result = RenderedImage(try render(shot(), decoration).image)
        for (column, row) in [(0, 0), (139, 0), (0, 99), (139, 99), (70, 10), (10, 50), (130, 90)] {
            #expect(
                isNear(result.pixel(column: column, row: row), 43, 43, 47, within: 1),
                "\(column), \(row)")
        }
    }

    @Test("the plain colors are the six of the panel")
    func solidColors() throws {
        let expected: [(DecorationSolid, Int, Int, Int)] = [
            (.white, 255, 255, 255), (.silver, 233, 233, 238), (.charcoal, 43, 43, 47),
            (.blue, 10, 122, 255), (.orange, 255, 159, 10), (.green, 48, 178, 90),
        ]
        for (solid, red, green, blue) in expected {
            let result = try render(shot(), plain(.solid(solid)))
            #expect(isNear(pixel(result, 2, 2), red, green, blue, within: 1), "\(solid)")
        }
    }

    @Test("a color of the user's own fills the margin as a plain color does, and is opaque")
    func customMargin() throws {
        let decoration = plain(.custom(DecorationColor(120, 40, 140)))
        let result = RenderedImage(try render(shot(), decoration).image)
        for (column, row) in [(0, 0), (139, 0), (0, 99), (139, 99), (70, 10), (10, 50), (130, 90)] {
            #expect(
                isNear(result.pixel(column: column, row: row), 120, 40, 140, within: 1),
                "\(column), \(row)")
        }
    }

    @Test("every color of the user's own is drawn as it is, from black to white")
    func customColors() throws {
        let colors = [
            DecorationColor(0, 0, 0), DecorationColor(255, 255, 255), DecorationColor(1, 2, 3),
            DecorationColor(254, 253, 252), DecorationColor.standard, DecorationColor(255, 0, 0),
            DecorationColor(0, 255, 0), DecorationColor(0, 0, 255), DecorationColor(128, 128, 128),
        ]
        for color in colors {
            let result = try render(shot(), plain(.custom(color)))
            #expect(
                isNear(
                    pixel(result, 2, 2), Int(color.red), Int(color.green), Int(color.blue),
                    within: 1), "\(color.hex)")
        }
    }

    @Test("a color that is the one of a plain color is drawn the same as that plain color")
    func customLikeSolid() throws {
        let solid = RenderedImage(try render(shot(), plain(.solid(.orange))).image)
        let custom = RenderedImage(
            try render(shot(), plain(.custom(DecorationColor(255, 159, 10)))).image)
        #expect(solid.width == custom.width && solid.height == custom.height)
        var differing = 0
        for row in 0..<solid.height {
            for column in 0..<solid.width {
                let one = solid.pixel(column: column, row: row)
                let other = custom.pixel(column: column, row: row)
                if one.red != other.red || one.green != other.green || one.blue != other.blue
                    || one.alpha != other.alpha
                {
                    differing += 1
                }
            }
        }
        #expect(differing == 0)
    }

    @Test("a gradient goes from its first color at the top left to its second at the bottom right")
    func gradientMargin() throws {
        // A square frame, so that its corners are where the line of the gradient ends.
        let square = Shot(
            image: TestImages.flat(width: 60, height: 60, red: 1, green: 1, blue: 1), scale: 1)
        let result = try render(square, plain(.gradient(.indigo)))
        #expect(isNear(pixel(result, 0, 0), 91, 141, 239, within: 4))
        #expect(isNear(pixel(result, 99, 99), 122, 90, 248, within: 4))
        // On the other diagonal the color is the same at both ends: the middle of it.
        let topRight = pixel(result, 99, 0)
        let bottomLeft = pixel(result, 0, 99)
        #expect(abs(Int(topRight.red) - Int(bottomLeft.red)) <= 3)
        #expect(abs(Int(topRight.blue) - Int(bottomLeft.blue)) <= 3)
        #expect(Int(topRight.red) > 91 && Int(topRight.red) < 122)
    }

    @Test("with no wallpaper to draw, a wallpaper background is the standard gradient")
    func wallpaperGone() throws {
        let decoration = Decoration(
            style: DecorationStyle(background: .wallpaper, margin: 20, cornerRadius: 0, shadow: 0),
            wallpaper: nil)
        let square = Shot(
            image: TestImages.flat(width: 60, height: 60, red: 1, green: 1, blue: 1), scale: 1)
        let result = try render(square, decoration)
        #expect(isNear(pixel(result, 0, 0), 91, 141, 239, within: 4))
        #expect(isNear(pixel(result, 99, 99), 122, 90, 248, within: 4))
    }

    /// 100 × 100: red at the top left, green at the top right, blue at the bottom left, yellow at
    /// the bottom right.
    private func quadrants(size: Int = 100) -> CGImage {
        TestImages.drawn(width: size, height: size) { context in
            let half = CGFloat(size) / 2
            let colors: [(CGFloat, CGFloat, CGFloat)] = [
                (1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0),
            ]
            for (index, color) in colors.enumerated() {
                context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
                context.fill(
                    CGRect(
                        x: CGFloat(index % 2) * half, y: CGFloat(index / 2) * half, width: half,
                        height: half))
            }
        }
    }

    @Test("the wallpaper is drawn the right way up, covering the frame")
    func wallpaperIsUpright() throws {
        // A frame of 100 × 100: 60 × 60 and a margin of 20.
        let square = Shot(
            image: TestImages.flat(width: 60, height: 60, red: 1, green: 1, blue: 1), scale: 1)
        let decoration = Decoration(
            style: DecorationStyle(background: .wallpaper, margin: 20, cornerRadius: 0, shadow: 0),
            wallpaper: quadrants())
        let result = try render(square, decoration)
        #expect(isNear(pixel(result, 5, 5), 255, 0, 0, within: 2))
        #expect(isNear(pixel(result, 94, 5), 0, 255, 0, within: 2))
        #expect(isNear(pixel(result, 5, 94), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 94, 94), 255, 255, 0, within: 2))
    }

    @Test("a wallpaper that is wider than the frame is cut at the sides, in the middle")
    func wallpaperIsCentered() throws {
        // 200 × 100: blue in the left half and green in the right half. In a frame of 100 × 100
        // it is shown at its own size, with the middle 100 columns in it: the left half of the
        // frame is blue and the right half green.
        let wide = TestImages.drawn(width: 200, height: 100) { context in
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            context.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
            context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        }
        let square = Shot(
            image: TestImages.flat(width: 60, height: 60, red: 1, green: 1, blue: 1), scale: 1)
        let decoration = Decoration(
            style: DecorationStyle(background: .wallpaper, margin: 20, cornerRadius: 0, shadow: 0),
            wallpaper: wide)
        let result = try render(square, decoration)
        #expect(isNear(pixel(result, 3, 50), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 46, 3), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 54, 3), 0, 255, 0, within: 2))
        #expect(isNear(pixel(result, 96, 50), 0, 255, 0, within: 2))
    }

    @Test("a wallpaper that has to be made much larger is blurred, one that does not is sharp")
    func wallpaperBlur() throws {
        let big = Shot(
            image: TestImages.flat(width: 200, height: 200, red: 1, green: 1, blue: 1), scale: 1)
        func halves(_ size: Int) -> CGImage {
            TestImages.drawn(width: size, height: size) { context in
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: size / 2, height: size))
                context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
                context.fill(CGRect(x: size / 2, y: 0, width: size / 2, height: size))
            }
        }
        // The frame is 200 + 2 × 20 = 240 square: 240 / 40 = 6 times the wallpaper.
        let blurred = try render(
            big,
            Decoration(
                style: DecorationStyle(
                    background: .wallpaper, margin: 20, cornerRadius: 0, shadow: 0),
                wallpaper: halves(40)))
        let nearMiddle = pixel(blurred, 100, 8)
        #expect(nearMiddle.blue > 30 && nearMiddle.red > 30, "\(nearMiddle)")
        // 240 / 200 = 1.2 times: sharp, so ten pixels from the middle it is a pure color.
        let sharp = try render(
            big,
            Decoration(
                style: DecorationStyle(
                    background: .wallpaper, margin: 20, cornerRadius: 0, shadow: 0),
                wallpaper: halves(200)))
        #expect(isNear(pixel(sharp, 100, 8), 255, 0, 0, within: 3))
        #expect(isNear(pixel(sharp, 140, 8), 0, 0, 255, within: 3))
    }

    // MARK: The corners

    @Test("the corners of the picture are round: the pixel at the corner is not the picture's")
    func roundCorners() throws {
        let decoration = Decoration(
            style: DecorationStyle(
                background: .transparent, margin: 20, cornerRadius: 12, shadow: 0),
            wallpaper: nil)
        let result = RenderedImage(try render(shot(), decoration).image)
        // The corner pixel is outside the circle, and so is transparent.
        #expect(result.pixel(column: 20, row: 20).alpha == 0)
        #expect(result.pixel(column: 119, row: 79).alpha == 0)
        // The middle of an edge is not.
        #expect(result.pixel(column: 70, row: 20).alpha == 255)
        #expect(result.pixel(column: 20, row: 50).alpha == 255)
        // 12 points in from the corner on both axes it is the picture.
        #expect(result.pixel(column: 20 + 12, row: 20 + 12).alpha == 255)
    }

    @Test("with no radius the corners are square")
    func squareCorners() throws {
        let result = RenderedImage(try render(shot(), plain(.transparent)).image)
        #expect(result.pixel(column: 20, row: 20).alpha == 255)
        #expect(result.pixel(column: 119, row: 79).alpha == 255)
    }

    @Test("a plain color shows through the cut corners, and nothing else does")
    func colorInTheCorners() throws {
        let decoration = Decoration(
            style: DecorationStyle(
                background: .solid(.white), margin: 20, cornerRadius: 12, shadow: 0),
            wallpaper: nil)
        let result = RenderedImage(try render(shot(), decoration).image)
        #expect(isNear(result.pixel(column: 20, row: 20), 255, 255, 255, within: 3))
        #expect(isNear(result.pixel(column: 119, row: 79), 255, 255, 255, within: 3))
    }

    @Test("a screenshot with a transparent corner shows the background through it")
    func transparentScreenshotCorner() throws {
        let window = Shot(
            image: TestImages.drawn(width: 100, height: 60) { context in
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 100, height: 60))
                context.setBlendMode(.clear)
                context.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
            }, scale: 1)
        let result = try render(window, plain(.solid(.charcoal)))
        #expect(isNear(pixel(result, 22, 22), 43, 43, 47, within: 1))
        #expect(isNear(pixel(result, 40, 40), 255, 0, 0, within: 0))
    }

    // MARK: The shadow

    @Test("the shadow is under the picture and not over it, and black")
    func shadowIsBelow() throws {
        let decoration = Decoration(
            style: DecorationStyle(
                background: .transparent, margin: 60, cornerRadius: 0, shadow: 100),
            wallpaper: nil)
        let result = RenderedImage(try render(shot(), decoration).image)
        // The picture is at 60...160 by 60...120 in an image of 220 × 180.
        let below = result.pixel(column: 110, row: 120 + 6)
        let above = result.pixel(column: 110, row: 60 - 6)
        #expect(below.alpha > above.alpha + 20, "below \(below.alpha), above \(above.alpha)")
        #expect(below.alpha > 40)
        // At the strongest the shadow is half opaque (0.12 + 0.0038 × 100 = 0.5), and nowhere
        // more: right under the picture, where it is darkest, it is no more than that.
        #expect(below.alpha <= 128, "below \(below.alpha)")
        #expect(result.pixel(column: 110, row: 120 + 1).alpha <= 128)
        #expect(below.red < 8 && below.green < 8 && below.blue < 8)
        // The corner of the image is out of its reach.
        #expect(result.pixel(column: 0, row: 0).alpha < 4)
    }

    @Test("with no shadow there is none, and the margin stays as transparent as it was")
    func noShadow() throws {
        let result = RenderedImage(try render(shot(), plain(.transparent, margin: 60)).image)
        #expect(result.pixel(column: 110, row: 126).alpha == 0)
    }

    @Test("the shadow is darker on a lighter background: it is a shadow, not a frame")
    func shadowOnAColor() throws {
        let decoration = Decoration(
            style: DecorationStyle(
                background: .solid(.white), margin: 60, cornerRadius: 0, shadow: 100),
            wallpaper: nil)
        let result = RenderedImage(try render(shot(), decoration).image)
        let below = result.pixel(column: 110, row: 126)
        let far = result.pixel(column: 4, row: 4)
        #expect(below.alpha == 255)
        #expect(Int(below.red) < Int(far.red) - 40, "\(below.red) \(far.red)")
    }

    // MARK: The annotations

    @Test("the annotations are drawn on the picture and cut with it: none is in the margin")
    func annotationsAreCut() throws {
        let rectangle = Annotation(
            id: 1, kind: .rectangle, start: CGPoint(x: -20, y: -20), end: CGPoint(x: 30, y: 30),
            style: AnnotationStyle(color: .green, width: .thin, isFilled: true))
        let result = try render(shot(), plain(.transparent), annotations: [rectangle])
        let green = pixel(result, 20 + 10, 20 + 10)
        #expect(green.alpha == 255 && green.green > 150 && green.red < 100, "\(green)")
        // Over the corner of the picture, in the margin: nothing.
        #expect(pixel(result, 20 - 8, 20 - 8).alpha == 0)
        #expect(pixel(result, 20 - 8, 20 + 10).alpha == 0)
        #expect(pixel(result, 20 + 10, 20 - 8).alpha == 0)
    }

    @Test("an annotation on a Retina screenshot is where it is in points, in the margin's frame")
    func annotationsOnRetina() throws {
        let retina = Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 2)
        let rectangle = Annotation(
            id: 1, kind: .rectangle, start: CGPoint(x: 10, y: 10), end: CGPoint(x: 30, y: 30),
            style: AnnotationStyle(color: .green, width: .thin, isFilled: true))
        let result = try render(retina, plain(.solid(.white), margin: 10), annotations: [rectangle])
        // 10 points of margin are 20 pixels; the rectangle is at 20 to 60 pixels of the picture.
        let inside = pixel(result, 20 + 40, 20 + 40)
        #expect(inside.green > 150 && inside.red < 100, "\(inside)")
        let outside = pixel(result, 20 + 70, 20 + 40)
        #expect(isRed(outside) || outside.red > 200)
    }

    // MARK: Whether the whole image is opaque

    @Test("with any background but nothing, no pixel of the image is transparent")
    func opaque() throws {
        for background in [
            DecorationBackground.gradient(.sunset), .custom(DecorationColor(120, 40, 140)),
        ] {
            let decoration = Decoration(
                style: DecorationStyle(
                    background: background, margin: 30, cornerRadius: 24, shadow: 60),
                wallpaper: nil)
            let result = RenderedImage(try render(shot(), decoration).image)
            var transparent = 0
            for row in 0..<result.height {
                for column in 0..<result.width
                where result.pixel(column: column, row: row).alpha != 255 {
                    transparent += 1
                }
            }
            #expect(transparent == 0, "\(background)")
        }
    }

    // MARK: The picture of the user's own

    /// A decoration with `picture` as the picture of the user's own and no margin of shadow or
    /// corners: the background is all that the margin shows.
    private func ownPicture(_ picture: CGImage?, wallpaper: CGImage? = nil) -> Decoration {
        Decoration(
            style: DecorationStyle(
                background: .customImage, margin: 20, cornerRadius: 0, shadow: 0),
            wallpaper: wallpaper, customImage: picture)
    }

    private var square: Shot {
        Shot(image: TestImages.flat(width: 60, height: 60, red: 1, green: 1, blue: 1), scale: 1)
    }

    @Test("with no picture of the user's own to draw, that background is the standard gradient")
    func customImageGone() throws {
        let result = try render(square, ownPicture(nil))

        #expect(isNear(pixel(result, 0, 0), 91, 141, 239, within: 4))
        #expect(isNear(pixel(result, 99, 99), 122, 90, 248, within: 4))
    }

    @Test("the picture of the user's own is drawn the right way up, covering the frame")
    func customImageIsUpright() throws {
        // A frame of 100 × 100: 60 × 60 and a margin of 20.
        let result = try render(square, ownPicture(quadrants()))

        #expect(isNear(pixel(result, 5, 5), 255, 0, 0, within: 2))
        #expect(isNear(pixel(result, 94, 5), 0, 255, 0, within: 2))
        #expect(isNear(pixel(result, 5, 94), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 94, 94), 255, 255, 0, within: 2))
    }

    @Test("a picture of the user's own that is wider than the frame is cut at the sides")
    func customImageIsCentered() throws {
        // 200 × 100, blue in the left half and green in the right half: in a frame of 100 × 100
        // the middle 100 columns are what is seen.
        let wide = TestImages.drawn(width: 200, height: 100) { context in
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            context.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
            context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        }

        let result = try render(square, ownPicture(wide))

        #expect(isNear(pixel(result, 3, 50), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 46, 3), 0, 0, 255, within: 2))
        #expect(isNear(pixel(result, 54, 3), 0, 255, 0, within: 2))
        #expect(isNear(pixel(result, 96, 50), 0, 255, 0, within: 2))
    }

    @Test(
        "a picture of the user's own that is much smaller than the frame is blurred, and a large one is sharp"
    )
    func customImageBlur() throws {
        let big = Shot(
            image: TestImages.flat(width: 200, height: 200, red: 1, green: 1, blue: 1), scale: 1)
        func halves(_ size: Int) -> CGImage {
            TestImages.drawn(width: size, height: size) { context in
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: size / 2, height: size))
                context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
                context.fill(CGRect(x: size / 2, y: 0, width: size / 2, height: size))
            }
        }
        // The frame is 200 + 2 × 20 = 240 square: 240 / 40 = 6 times the picture.
        let blurred = try render(big, ownPicture(halves(40)))
        let nearMiddle = pixel(blurred, 100, 8)
        #expect(nearMiddle.blue > 30 && nearMiddle.red > 30, "\(nearMiddle)")
        // 240 / 200 = 1.2 times: sharp, so ten pixels from the middle it is a pure color.
        let sharp = try render(big, ownPicture(halves(200)))
        #expect(isNear(pixel(sharp, 100, 8), 255, 0, 0, within: 3))
        #expect(isNear(pixel(sharp, 140, 8), 0, 0, 255, within: 3))
    }

    @Test("each of the two pictures is drawn for its own background, and not for the other's")
    func twoPicturesAreNotMixed() throws {
        let red = TestImages.flat(width: 100, height: 100, red: 1, green: 0, blue: 0)
        let blue = TestImages.flat(width: 100, height: 100, red: 0, green: 0, blue: 1)
        func decoration(_ background: DecorationBackground) -> Decoration {
            Decoration(
                style: DecorationStyle(
                    background: background, margin: 20, cornerRadius: 0, shadow: 0),
                wallpaper: red, customImage: blue)
        }

        let wallpaper = try render(square, decoration(.wallpaper))
        let own = try render(square, decoration(.customImage))

        #expect(isNear(pixel(wallpaper, 5, 5), 255, 0, 0, within: 2))
        #expect(isNear(pixel(own, 5, 5), 0, 0, 255, within: 2))
    }

    @Test("with the picture of the user's own behind, the screenshot is exact and the image opaque")
    func customImageIsOpaqueAndTheScreenshotIsExact() throws {
        let original = RenderedImage(shot().image)
        let decoration = Decoration(
            style: DecorationStyle(
                background: .customImage, margin: 20, cornerRadius: 12, shadow: 60),
            customImage: quadrants())
        let result = RenderedImage(try render(shot(), decoration).image)

        var transparent = 0
        for row in 0..<result.height {
            for column in 0..<result.width where result.pixel(column: column, row: row).alpha != 255
            {
                transparent += 1
            }
        }
        #expect(transparent == 0)
        // The middle of the screenshot is the same pixels, as it is over any background.
        for (column, row) in [(30, 30), (70, 30), (30, 50), (90, 50)] {
            let before = original.pixel(column: column, row: row)
            let after = result.pixel(column: column + 20, row: row + 20)
            #expect(
                before.red == after.red && before.green == after.green
                    && before.blue == after.blue, "\(column), \(row)")
        }
    }

    @Test("a picture of the user's own that is see-through in places is over white, and opaque")
    func customImageThatIsSeeThroughIsOverWhite() throws {
        // A PNG with no background: clear on the left half, red through half of the way in the
        // next quarter, and red.
        let seeThrough = TestImages.drawn(width: 100, height: 100) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
            context.fill(CGRect(x: 50, y: 0, width: 25, height: 100))
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 75, y: 0, width: 25, height: 100))
        }
        // A frame of 100 × 100, as the picture is: the screenshot is 60 × 60 and the margin 20.
        let square = Shot(
            image: TestImages.flat(width: 60, height: 60, red: 0, green: 0, blue: 0), scale: 1)
        let decoration = Decoration(
            style: DecorationStyle(
                background: .customImage, margin: 20, cornerRadius: 0, shadow: 0),
            customImage: seeThrough)
        let result = try render(square, decoration)

        #expect(isNear(pixel(result, 5, 50), 255, 255, 255, within: 2))
        #expect(isNear(pixel(result, 5, 94), 255, 255, 255, within: 2))
        #expect(isNear(pixel(result, 62, 5), 255, 128, 128, within: 4))
        #expect(isNear(pixel(result, 94, 5), 255, 0, 0, within: 2))

        let whole = RenderedImage(result.image)
        var transparent = 0
        for row in 0..<whole.height {
            for column in 0..<whole.width where whole.pixel(column: column, row: row).alpha != 255 {
                transparent += 1
            }
        }
        #expect(transparent == 0)
    }
}
