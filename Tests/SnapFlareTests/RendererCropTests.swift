import CoreGraphics
import Testing

@testable import SnapFlare

/// The picture the editor hands over when it is cut (F-005, M10.2): the part of the screenshot
/// that is kept, with the annotations on it. It is made from the whole screenshot, so it is the
/// same as drawing everything and then cutting. The screenshots are 100 × 60 points: 200 × 120
/// pixels at scale 2, and 100 × 60 pixels at scale 1.
@Suite("RendererCrop")
struct RendererCropTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A screenshot whose pixels tell where they are: red is the column and green is the row,
    /// and blue makes a checker of squares of 8 pixels, so that a mosaic has something to blur.
    private func shot(scale: CGFloat = 2, displayP3: Bool = false) -> Shot {
        let width = Int(100 * scale)
        let height = Int(60 * scale)
        let image = TestImages.drawn(width: width, height: height, displayP3: displayP3) {
            context in
            for row in 0..<height {
                for column in 0..<width {
                    let checker: CGFloat = (column / 8 + row / 8) % 2 == 0 ? 1 : 0
                    context.setFillColor(
                        red: CGFloat(column) / 255, green: CGFloat(row) / 255, blue: checker,
                        alpha: 1)
                    context.fill(CGRect(x: column, y: row, width: 1, height: 1))
                }
            }
        }
        return Shot(image: image, scale: scale)
    }

    /// One of every kind that draws on the picture, over places that the crops below cut
    /// through. The region comes first, as the editor keeps them.
    private var marks: [Annotation] {
        [
            Annotation(
                id: 1, kind: .region, start: point(60, 5), end: point(95, 25),
                style: AnnotationStyle(effect: .blur, strength: .strong), isAuto: true),
            Annotation(
                id: 2, kind: .rectangle, start: point(20, 10), end: point(60, 40),
                style: AnnotationStyle(color: .green, isFilled: true)),
            Annotation(
                id: 3, kind: .mosaic, start: point(30, 30), end: point(70, 30),
                points: [point(30, 30), point(50, 35), point(70, 30)],
                style: AnnotationStyle(width: .medium, effect: .pixelate, strength: .medium)),
            Annotation(
                id: 4, kind: .ellipse, start: point(45, 15), end: point(90, 55),
                style: AnnotationStyle(color: .red, width: .medium)),
            Annotation(
                id: 5, kind: .spotlight, start: point(25, 15), end: point(75, 45),
                style: AnnotationStyle(dim: .medium)),
            Annotation(
                id: 6, kind: .arrow, start: point(5, 55), end: point(95, 8),
                style: AnnotationStyle(color: .blue, width: .medium)),
            Annotation(
                id: 7, kind: .pen, start: point(10, 10), end: point(90, 10),
                points: [
                    point(10, 10), point(30, 50), point(50, 12), point(70, 48), point(90, 10),
                ],
                style: AnnotationStyle(color: .orange, width: .thick)),
        ]
    }

    private func rendered(
        _ shot: Shot, _ annotations: [Annotation], crop: CGRect? = nil
    ) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot, annotations: annotations, crop: crop))
        return RenderedImage(result.image)
    }

    /// Whether no component of the two pixels is more than `tolerance` apart.
    private func same(
        _ first: RenderedImage.Pixel, _ second: RenderedImage.Pixel, within tolerance: Int
    ) -> Bool {
        abs(Int(first.red) - Int(second.red)) <= tolerance
            && abs(Int(first.green) - Int(second.green)) <= tolerance
            && abs(Int(first.blue) - Int(second.blue)) <= tolerance
            && abs(Int(first.alpha) - Int(second.alpha)) <= tolerance
    }

    /// How many pixels of `cut` are not the pixels of `whole` that `window` stands for, where
    /// `window` is in pixels, counted from the top left. A picture that is drawn on is allowed
    /// one step of a component: the coverage of a pixel at the soft edge of a line can round off
    /// the other way when the picture is drawn at another place of a bitmap. The pixels of a
    /// screenshot that is only cut are not: they are the same.
    private func mismatches(
        _ cut: RenderedImage, _ whole: RenderedImage, window: CGRect, tolerance: Int = 0
    ) -> Int {
        var count = 0
        for row in 0..<cut.height {
            for column in 0..<cut.width {
                let theirs = whole.pixel(
                    column: Int(window.minX) + column, row: Int(window.minY) + row)
                if !same(cut.pixel(column: column, row: row), theirs, within: tolerance) {
                    count += 1
                }
            }
        }
        return count
    }

    // MARK: Nothing drawn

    @Test("with nothing drawn, a crop is the pixels that were kept, untouched")
    func onlyACrop() throws {
        for displayP3 in [false, true] {
            let original = shot(displayP3: displayP3)
            let result = try #require(
                Renderer.render(
                    original, annotations: [], crop: CGRect(x: 30, y: 10, width: 40, height: 30)))

            #expect(result.image.width == 80)
            #expect(result.image.height == 60)
            #expect(result.scale == 2)
            #expect(result.pointSize == CGSize(width: 40, height: 30))
            let kept = result.image.colorSpace?.name as String?
            let wanted = original.image.colorSpace?.name as String?
            #expect(kept == wanted)
            let cut = RenderedImage(result.image)
            let whole = RenderedImage(original.image)
            #expect(
                mismatches(cut, whole, window: CGRect(x: 60, y: 20, width: 80, height: 60)) == 0)
        }
    }

    @Test("a crop of the whole screenshot is the screenshot itself, untouched")
    func wholeCrop() throws {
        let original = shot()
        let result = try #require(
            Renderer.render(
                original, annotations: [], crop: CGRect(x: 0, y: 0, width: 100, height: 60)))

        #expect(result.image === original.image)
        #expect(result.scale == original.scale)
    }

    // MARK: Drawn on

    @Test("with annotations, a crop is the same as cutting the picture that was drawn whole")
    func sameAsCutting() throws {
        let crops: [(scale: CGFloat, crop: CGRect)] = [
            (2, CGRect(x: 30, y: 10, width: 40, height: 30)),
            (2, CGRect(x: 24.5, y: 12.5, width: 51, height: 35.5)),
            (2, CGRect(x: 0, y: 0, width: 40, height: 30)),
            (2, CGRect(x: 60, y: 30, width: 40, height: 30)),
            (1, CGRect(x: 25, y: 12, width: 50, height: 36)),
            (1, CGRect(x: 33, y: 21, width: 17, height: 9)),
        ]
        for (scale, crop) in crops {
            let original = shot(scale: scale)
            let whole = try rendered(original, marks)
            let cut = try rendered(original, marks, crop: crop)

            #expect(cut.width == Int(crop.width * scale), "crop \(crop) at \(scale)")
            #expect(cut.height == Int(crop.height * scale), "crop \(crop) at \(scale)")
            let window = CGRect(
                x: crop.minX * scale, y: crop.minY * scale, width: crop.width * scale,
                height: crop.height * scale)
            #expect(
                mismatches(cut, whole, window: window, tolerance: 1) == 0,
                "crop \(crop) at \(scale)")
        }
    }

    @Test("a crop of the whole screenshot, drawn on, is the same picture as no crop")
    func wholeCropDrawnOn() throws {
        let original = shot()
        let plain = try rendered(original, marks)
        let cut = try rendered(
            original, marks, crop: CGRect(x: 0, y: 0, width: 100, height: 60))

        #expect(cut.width == plain.width && cut.height == plain.height)
        #expect(mismatches(cut, plain, window: CGRect(x: 0, y: 0, width: 200, height: 120)) == 0)
    }

    @Test("an annotation that is wholly outside the crop adds nothing to it")
    func outsideTheCrop() throws {
        let original = shot()
        let crop = CGRect(x: 70, y: 30, width: 30, height: 30)
        let outside = Annotation(
            id: 1, kind: .rectangle, start: point(5, 5), end: point(30, 25),
            style: AnnotationStyle(color: .green, isFilled: true))

        let plain = try rendered(original, [], crop: crop)
        let drawn = try rendered(original, [outside], crop: crop)

        #expect(mismatches(drawn, plain, window: CGRect(x: 0, y: 0, width: 60, height: 60)) == 0)
    }

    @Test("the dark of a spotlight is over all of the crop, even where its hole is not")
    func darkOverTheCrop() throws {
        let original = shot()
        let crop = CGRect(x: 80, y: 0, width: 20, height: 20)
        let spotlight = Annotation(
            id: 1, kind: .spotlight, start: point(10, 10), end: point(50, 50),
            style: AnnotationStyle(dim: .medium))

        let cut = try rendered(original, [spotlight], crop: crop)
        let untouched = RenderedImage(original.image)

        // 55 percent of black over the pixels, which are 160 to 199 across and 0 to 39 down.
        for row in stride(from: 0, to: 40, by: 7) {
            for column in stride(from: 0, to: 40, by: 7) {
                let mine = cut.pixel(column: column, row: row)
                let theirs = untouched.pixel(column: 160 + column, row: row)
                #expect(abs(Double(mine.red) - Double(theirs.red) * 0.45) <= 2)
                #expect(abs(Double(mine.green) - Double(theirs.green) * 0.45) <= 2)
                #expect(abs(Double(mine.blue) - Double(theirs.blue) * 0.45) <= 2)
                #expect(mine.alpha == 255)
            }
        }
    }

    @Test("the picture keeps its density and its color space, cut and drawn on")
    func sameFormat() throws {
        let original = shot(displayP3: true)
        let result = try #require(
            Renderer.render(
                original, annotations: marks, crop: CGRect(x: 30, y: 10, width: 40, height: 30)))

        #expect(result.image.width == 80)
        #expect(result.image.height == 60)
        #expect(result.scale == 2)
        #expect(result.pointSize == CGSize(width: 40, height: 30))
        let name = result.image.colorSpace?.name as String?
        #expect(name == CGColorSpace.displayP3 as String)
    }

    // MARK: A crop that does not fit

    @Test("the part of a crop that is beyond the screenshot is left off")
    func beyondTheScreenshot() throws {
        let original = shot()
        let crop = CGRect(x: 80, y: 40, width: 100, height: 100)

        let whole = try rendered(original, marks)
        let cut = try rendered(original, marks, crop: crop)

        #expect(cut.width == 40)
        #expect(cut.height == 40)
        #expect(
            mismatches(
                cut, whole, window: CGRect(x: 160, y: 80, width: 40, height: 40), tolerance: 1)
                == 0)
    }

    @Test("a crop that is not on the screenshot makes no picture")
    func offTheScreenshot() {
        let original = shot()
        let crop = CGRect(x: 500, y: 500, width: 10, height: 10)

        #expect(Renderer.render(original, annotations: [], crop: crop) == nil)
        #expect(Renderer.render(original, annotations: marks, crop: crop) == nil)
    }
}
