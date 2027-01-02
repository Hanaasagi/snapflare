import CoreGraphics
import Testing

@testable import SnapFlare

/// How a text annotation is drawn into the picture (F-005, M3.2b): the words in their color, the
/// background behind them, where the ink may be, and where the text is in the order of the
/// annotations.
@Suite("RendererText")
struct RendererTextTests {
    /// 140 × 80 points: the left half is red and the right half blue. At scale 2 a point is two
    /// pixels.
    private let size = CGSize(width: 140, height: 80)

    /// A picture of `picture` points, which is the usual one unless a text is too large for it.
    private func shot(scale: CGFloat = 2, picture: CGSize? = nil) -> Shot {
        let points = picture ?? size
        return Shot(
            image: TestImages.redBlue(
                width: Int(points.width * scale), height: Int(points.height * scale)),
            scale: scale)
    }

    /// A picture with room for the whole box of `annotation` and some more, whatever its size is.
    private func picture(around annotation: Annotation) -> CGSize {
        CGSize(width: ceil(annotation.box.maxX) + 20, height: ceil(annotation.box.maxY) + 20)
    }

    private func text(
        _ words: String, at origin: CGPoint = CGPoint(x: 10, y: 6),
        color: AnnotationColor = .green, size: TextSize = .pt24,
        background: Bool = false, id: Annotation.ID = 1
    ) -> Annotation {
        TextLayout.annotation(
            words, at: origin,
            style: AnnotationStyle(
                color: color, textSize: size, textBackground: background ? .solid : .none), id: id)
    }

    @Test func calloutExport() throws {
        var note = text("Hi")
        note.style.textBackground = .callout
        let x = note.box.midX
        let y = note.box.maxY
        note.connectCallout(to: CGPoint(x: x, y: 76))
        for scale: CGFloat in [1, 2] {
            let source = shot(scale: scale)
            let whole = try rendered(source, [note])
            for row in Int(y - 1)...Int(y + 12) {
                #expect(isGreen(pixel(whole, at: CGPoint(x: x, y: CGFloat(row)), scale: scale)))
            }
            let crop = CGRect(x: 0, y: y + 4, width: 100, height: 20)
            let clipped = try #require(Renderer.render(source, annotations: [note], crop: crop))
            #expect(
                isGreen(pixel(RenderedImage(clipped.image), at: CGPoint(x: x, y: 1), scale: scale)))
            #expect(!isInk(pixel(whole, at: CGPoint(x: x + 12, y: 70), scale: scale)))
        }
    }

    private func rendered(_ shot: Shot, _ annotations: [Annotation]) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot, annotations: annotations))
        return RenderedImage(result.image)
    }

    /// The frame of a box, which is in points with the origin at the top left, in the geometry of
    /// `RenderedImage.differences`: pixels, with the origin at the bottom left.
    private func frame(
        of box: CGRect, in image: RenderedImage, scale: CGFloat, outset: CGFloat = 0
    ) -> CGRect {
        CGRect(
            x: box.minX * scale - outset, y: CGFloat(image.height) - box.maxY * scale - outset,
            width: box.width * scale + 2 * outset, height: box.height * scale + 2 * outset)
    }

    private func pixel(_ image: RenderedImage, at point: CGPoint, scale: CGFloat)
        -> RenderedImage.Pixel
    {
        image.pixel(column: Int(point.x * scale), row: Int(point.y * scale))
    }

    // The sRGB colors of the palette, give or take what 8 bits and a color space round off.
    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    /// Green words, whole pixels or the edges of them, over the red or the blue of the picture,
    /// which have no green at all.
    private func isInk(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.green > 100
    }

    private func isBlueOfThePalette(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red <= 3 && abs(Int(pixel.green) - 122) <= 3
            && pixel.blue >= 252
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red >= 252 && pixel.green <= 3 && pixel.blue <= 3
    }

    private func isBlack(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red <= 3 && pixel.green <= 3 && pixel.blue <= 3
    }

    private func isWhite(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red >= 252 && pixel.green >= 252 && pixel.blue >= 252
    }

    private func isColor(_ pixel: RenderedImage.Pixel, _ color: AnnotationColor) -> Bool {
        let rgb = color.rgb
        return pixel.alpha == 255 && abs(Int(pixel.red) - Int((rgb.red * 255).rounded())) <= 3
            && abs(Int(pixel.green) - Int((rgb.green * 255).rounded())) <= 3
            && abs(Int(pixel.blue) - Int((rgb.blue * 255).rounded())) <= 3
    }

    /// How many pixels inside `box`, which is in points, are `test`.
    private func count(
        _ image: RenderedImage, in box: CGRect, scale: CGFloat,
        where test: (RenderedImage.Pixel) -> Bool
    ) -> Int {
        var count = 0
        for row in Int(box.minY * scale)..<Int((box.maxY * scale).rounded(.up)) {
            for column in Int(box.minX * scale)..<Int((box.maxX * scale).rounded(.up))
            where test(image.pixel(column: column, row: row)) {
                count += 1
            }
        }
        return count
    }

    /// The rectangle, in pixels counted from the top left, that holds all the pixels that are
    /// `test`.
    private func extent(
        of image: RenderedImage, where test: (RenderedImage.Pixel) -> Bool
    ) -> (columns: ClosedRange<Int>, rows: ClosedRange<Int>)? {
        var columns: ClosedRange<Int>?
        var rows: ClosedRange<Int>?
        for row in 0..<image.height {
            for column in 0..<image.width where test(image.pixel(column: column, row: row)) {
                columns =
                    columns.map { min($0.lowerBound, column)...max($0.upperBound, column) }
                    ?? column...column
                rows = rows.map { min($0.lowerBound, row)...max($0.upperBound, row) } ?? row...row
            }
        }
        guard let columns, let rows else { return nil }
        return (columns, rows)
    }

    // MARK: The words

    @Test("the words are drawn in the color of the style", arguments: [1, 2] as [CGFloat])
    func ink(scale: CGFloat) throws {
        let annotation = text("Hi")
        let image = try rendered(shot(scale: scale), [annotation])
        let ink = count(image, in: annotation.box, scale: scale) { isGreen($0) }
        // The two letters have stems and a dot, which are more than a few pixels.
        #expect(ink > Int(20 * scale * scale))
    }

    @Test("every color of the palette is drawn as itself")
    func palette() throws {
        for color in AnnotationColor.allCases {
            let annotation = text("Hi", color: color, size: .pt36)
            let image = try rendered(shot(), [annotation])
            let ink = count(image, in: annotation.box, scale: 2) { isColor($0, color) }
            #expect(ink > 40, "\(color)")
        }
    }

    @Test(
        "the ink is inside the box and nothing is drawn outside it",
        arguments: [1, 2] as [CGFloat], TextSize.allCases)
    func inkInTheBox(scale: CGFloat, size: TextSize) throws {
        let page = picture(around: text("Hig", size: size))
        let base = try rendered(shot(scale: scale, picture: page), [])
        for background in [false, true] {
            let annotation = text("Hig", size: size, background: background)
            let image = try rendered(shot(scale: scale, picture: page), [annotation])

            let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let all = image.differences(from: base, in: whole)
            // A pixel of margin: the edge of a background is smoothed over the pixel it is in.
            let inside = image.differences(
                from: base, in: frame(of: annotation.box, in: image, scale: scale, outset: 1))
            #expect(all > 0, "background \(background)")
            #expect(all == inside, "background \(background)")
        }
    }

    @Test(
        "the words are in the middle of the box: there is as much room at one side as at the other",
        arguments: [1, 2] as [CGFloat], TextSize.allCases)
    func centered(scale: CGFloat, size: TextSize) throws {
        // Capital letters have no descender, so the ink is as high as the letters are.
        let annotation = text("HI", size: size)
        let image = try rendered(
            shot(scale: scale, picture: picture(around: annotation)), [annotation])
        let found = try #require(extent(of: image) { isInk($0) })
        let middle = CGPoint(
            x: CGFloat(found.columns.lowerBound + found.columns.upperBound + 1) / 2 / scale,
            y: CGFloat(found.rows.lowerBound + found.rows.upperBound + 1) / 2 / scale)
        // The two ends of a letter are not as far from the edges of the words, so a point is
        // allowed, and more of them in a larger font, whose letters have more room at their
        // sides; the room round the words is 4 to 29 points wide and 2 to 14 high.
        let allowed = max(1.25, size.points / 24)
        #expect(abs(middle.x - annotation.box.midX) <= allowed)
        #expect(abs(middle.y - annotation.box.midY) <= allowed)
    }

    @Test(
        "a capital letter is as high as the font says in each of the eight sizes",
        arguments: [1, 2] as [CGFloat], TextSize.allCases)
    func eachSizeIsDrawnAtItsSize(scale: CGFloat, size: TextSize) throws {
        let annotation = text("H", size: size)
        let image = try rendered(
            shot(scale: scale, picture: picture(around: annotation)), [annotation])
        let found = try #require(extent(of: image) { isInk($0) })
        let height = CGFloat(found.rows.count) / scale
        // The height of the capitals of the font, give or take the soft edge of the ink.
        let capHeight = TextLayout.font(for: size).capHeight
        #expect(abs(height - capHeight) <= 1.5, "\(size): \(height) against \(capHeight)")
        // And the words are inside the room the box leaves round them.
        let padding = TextLayout.padding(for: size)
        #expect(CGFloat(found.rows.lowerBound) / scale >= annotation.box.minY + padding.height - 1)
        #expect(
            CGFloat(found.columns.lowerBound) / scale >= annotation.box.minX + padding.width - 1)
    }

    @Test("the words are upright and read from left to right, at any scale")
    func upright() throws {
        // An L is a stem with a bar at the foot: wide at the bottom, and only the stem at the top.
        for scale: CGFloat in [1, 2] {
            let image = try rendered(shot(scale: scale), [text("L", size: .pt36)])
            let found = try #require(extent(of: image) { isInk($0) })
            let top = image.runs(inRow: found.rows.lowerBound + Int(2 * scale)) { isInk($0) }
            let bottom = image.runs(inRow: found.rows.upperBound - Int(scale)) { isInk($0) }
            let stem = try #require(top.first)
            let bar = try #require(bottom.first)
            #expect(top.count == 1 && bottom.count == 1, "scale \(scale)")
            #expect(stem.count < bar.count / 2, "scale \(scale)")
            // The stem is at the left end of the bar.
            #expect(abs(stem.lowerBound - bar.lowerBound) <= Int(2 * scale), "scale \(scale)")
        }
    }

    @Test("the words are as large in points whatever the scale is")
    func sizeInPoints() throws {
        var sizes: [CGSize] = []
        for scale: CGFloat in [1, 2, 3] {
            let image = try rendered(shot(scale: scale), [text("Hig", size: .pt36)])
            let found = try #require(extent(of: image) { isInk($0) })
            sizes.append(
                CGSize(
                    width: CGFloat(found.columns.count) / scale,
                    height: CGFloat(found.rows.count) / scale))
        }
        for size in sizes {
            #expect(abs(size.width - sizes[0].width) <= 2)
            #expect(abs(size.height - sizes[0].height) <= 2)
        }
        // A text of 36 points is not a few points high, nor the size of the picture.
        #expect(sizes[0].height > 20 && sizes[0].height < 45)
    }

    // MARK: The background

    @Test("the background is the color of the style, with round corners")
    func background() throws {
        let annotation = text("Hi", color: .blue, background: true)
        let image = try rendered(shot(), [annotation])
        let box = annotation.box
        // Where the room round the words is: the left padding is 7 points.
        #expect(
            isBlueOfThePalette(pixel(image, at: CGPoint(x: box.minX + 2, y: box.midY), scale: 2)))
        #expect(
            isBlueOfThePalette(pixel(image, at: CGPoint(x: box.minX + 1, y: box.midY), scale: 2)))
        // The corner has a radius of 5 points: its very corner is the picture, and a little in
        // from it, along the diagonal, is the background.
        let corner = CGPoint(x: box.minX * 2, y: box.minY * 2)
        #expect(isRed(image.pixel(column: Int(corner.x) + 1, row: Int(corner.y) + 1)))
        #expect(isBlueOfThePalette(image.pixel(column: Int(corner.x) + 4, row: Int(corner.y) + 4)))
        // Right outside the box is the picture.
        #expect(isRed(pixel(image, at: CGPoint(x: box.minX - 1, y: box.midY), scale: 2)))
        #expect(isRed(pixel(image, at: CGPoint(x: box.minX + 5, y: box.minY - 1), scale: 2)))
    }

    @Test(
        "the words on a background are the color that reads on it",
        arguments: [
            (AnnotationColor.red, true), (.orange, false), (.yellow, false), (.green, false),
            (.blue, true), (.purple, true), (.black, true), (.white, false),
        ] as [(AnnotationColor, Bool)])
    func textOnBackground(color: AnnotationColor, whiteWords: Bool) throws {
        let annotation = text("Hig", color: color, size: .pt36, background: true)
        let image = try rendered(shot(), [annotation])
        let ink = count(image, in: annotation.box, scale: 2) {
            whiteWords ? isWhite($0) : isBlack($0)
        }
        let background = count(image, in: annotation.box, scale: 2) { isColor($0, color) }
        #expect(ink > 40, "\(color)")
        #expect(background > 400, "\(color)")
    }

    // MARK: Nothing to draw

    @Test("a text of no words and no background is nothing")
    func nothing() throws {
        let base = try rendered(shot(), [])
        let image = try rendered(shot(), [text("")])
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        #expect(image.differences(from: base, in: whole, tolerance: 0) == 0)
    }

    @Test("a text of no words, with a background, is only the background")
    func onlyTheBackground() throws {
        let annotation = text("", color: .purple, background: true)
        let image = try rendered(shot(), [annotation])
        let box = annotation.box
        // All of the inside, but the pixel at the edge, is the background.
        let inner = box.insetBy(dx: 1, dy: 1)
        let total = Int(inner.width * 2) * Int(inner.height * 2)
        #expect(count(image, in: inner, scale: 2) { isColor($0, .purple) } >= total - 80)
        #expect(count(image, in: inner, scale: 2) { isBlack($0) || isWhite($0) } == 0)
    }

    // MARK: The order

    private func filledRectangle(id: Annotation.ID) -> Annotation {
        Annotation(
            id: id, kind: .rectangle, start: CGPoint(x: 4, y: 2), end: CGPoint(x: 90, y: 74),
            style: AnnotationStyle(color: .black, width: .thick, isFilled: true))
    }

    @Test("a text is drawn over what comes before it and under what comes after it")
    func order() throws {
        let words = text("Hi")
        let over = try rendered(shot(), [filledRectangle(id: 2), words])
        let under = try rendered(shot(), [words, filledRectangle(id: 2)])
        #expect(count(over, in: words.box, scale: 2) { isGreen($0) } > 40)
        #expect(count(under, in: words.box, scale: 2) { isGreen($0) } == 0)
    }

    @Test("a mosaic after a text makes its words into blocks, and one before it leaves them sharp")
    func underAMosaic() throws {
        let words = text("Hi", id: 1)
        // A thick brush along the middle of the box, from before it to past it, so that the whole
        // box is well inside the stroke.
        let across = [
            CGPoint(x: words.box.minX - 4, y: words.box.midY),
            CGPoint(x: words.box.maxX + 4, y: words.box.midY),
        ]
        func mosaic(id: Annotation.ID) -> Annotation {
            Annotation(
                id: id, kind: .mosaic, start: across[0], end: across[1], points: across,
                style: AnnotationStyle(width: .thick))
        }

        let sharp = try rendered(shot(), [words])
        let covered = try rendered(shot(), [words, mosaic(id: 2)])
        let before = try rendered(shot(), [mosaic(id: 1), text("Hi", id: 2)])

        // The words are there without the mosaic.
        #expect(count(sharp, in: words.box, scale: 2) { isGreen($0) } > 40)
        // None of their green is left under it, since the stroke has blocks and not words...
        #expect(count(covered, in: words.box, scale: 2) { isGreen($0) } == 0)
        // ...but they are not gone: the picture has no green at all, so what green there is in the
        // blocks is the words, a tint of them.
        #expect(count(covered, in: words.box, scale: 2) { $0.green > 20 } > 100)
        // A mosaic that was drawn first is under the words, and leaves them sharp.
        #expect(count(before, in: words.box, scale: 2) { isGreen($0) } > 40)
    }

    @Test("a text that is out of the picture is not drawn, and one that is partly in is cut off")
    func edges() throws {
        let base = try rendered(shot(), [])
        let whole = CGRect(x: 0, y: 0, width: base.width, height: base.height)

        let away = text("Hi", at: CGPoint(x: 500, y: 6))
        let outside = try rendered(shot(), [away])
        #expect(outside.differences(from: base, in: whole, tolerance: 0) == 0)

        // Half of the box is beyond the left edge.
        let cut = text("Hi", at: CGPoint(x: -20, y: 6), background: true)
        let image = try rendered(shot(), [cut])
        #expect(image.width == base.width && image.height == base.height)
        #expect(image.differences(from: base, in: whole) > 0)
        // In the room above the words, where there are none.
        #expect(isGreen(pixel(image, at: CGPoint(x: 1, y: cut.box.minY + 1), scale: 2)))
    }

    // MARK: Threads

    /// The exporter draws on a background task (`EditorExporter` → `Task.detached` → `Renderer`).
    /// Each call builds its own TextKit stack, so the thread does not change the picture. Pure
    /// Chinese at one pixel to a point can differ between the first draw and a later one on the
    /// *same* thread (glyph cache); that is not about the thread, and is left out here (ADR-021
    /// fact 1, L4 step 9).
    @Test(
        "a text looks the same off the main thread as on it",
        arguments: [
            ("Hello", TextSize.pt24, false, CGFloat(1)),
            ("Hello", .pt36, true, 2),
            ("Two\nlines\nand a gap", .pt16, false, 2),
            ("纯中文的一行字", .pt24, false, 2),
            ("中英 mixed 文", .pt24, true, 2),
            ("Ends with a break\n", .pt24, true, 1),
            ("Hi", .pt96, true, 2),
        ] as [(String, TextSize, Bool, CGFloat)])
    func sameLookOffTheMainThread(
        words: String, size: TextSize, background: Bool, scale: CGFloat
    ) async throws {
        let shot = shot(scale: scale)
        let annotation = text(words, color: .green, size: size, background: background)
        // The suite is not on the main actor; pin this draw so it is the side the canvas uses.
        let onMain = try await MainActor.run { try rendered(shot, [annotation]) }
        let offMain = await Task.detached(priority: .userInitiated) {
            Renderer.render(shot, annotations: [annotation])
        }.value
        let image = RenderedImage(try #require(offMain).image)
        #expect(image.width == onMain.width && image.height == onMain.height)
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        #expect(image.differences(from: onMain, in: whole, tolerance: 0) == 0)
    }
}
