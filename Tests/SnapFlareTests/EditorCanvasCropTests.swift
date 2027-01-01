import AppKit
import Testing

@testable import SnapFlare

/// The canvas when the picture is cut, and when the crop tool has a choice (F-005, M10.2). The
/// screenshot is 800 × 500 points, red on the left half and blue on the right half. No window or
/// screen is involved, so what the scroll view and the real window do with the canvas is for L4,
/// and so is that the canvas draws again when the choice changes: a view in no window never needs
/// display.
@MainActor
@Suite("EditorCanvasCrop")
struct EditorCanvasCropTests {
    private static let padding = EditorGeometry.canvasPadding
    private static let whole = CGRect(x: 0, y: 0, width: 800, height: 500)
    /// The part that is kept in most of the tests: 300 × 200 points from (300, 100). The line
    /// between the red and the blue is 100 points from its left edge.
    private static let cut = CGRect(x: 300, y: 100, width: 300, height: 200)

    private func makeState(pixelScale: CGFloat = 1) -> EditorState {
        EditorState(
            imageSize: Self.whole.size, viewport: CGSize(width: 900, height: 600),
            pixelScale: pixelScale)
    }

    private func makeView(_ state: EditorState, scale: CGFloat = 1) -> EditorCanvasView {
        let shot = Shot(
            image: TestImages.redBlue(width: Int(800 * scale), height: Int(500 * scale)),
            scale: scale)
        let view = EditorCanvasView(shot: shot, state: state)
        // The light appearance, so that the color of the border does not depend on the machine.
        view.appearance = NSAppearance(named: .aqua)
        return view
    }

    private func render(_ view: NSView) throws -> RenderedImage {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width),
                pixelsHigh: Int(view.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0))
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    /// The pixel of the canvas for a point of the screenshot, when `picture` is what it shows.
    private func pixel(
        _ image: RenderedImage, _ x: CGFloat, _ y: CGFloat, in picture: CGRect
    ) -> RenderedImage.Pixel {
        image.pixel(
            column: Int(x - picture.minX + Self.padding),
            row: Int(y - picture.minY + Self.padding))
    }

    private func isRed(_ p: RenderedImage.Pixel) -> Bool {
        p.red >= 252 && p.green <= 3 && p.blue <= 3
    }

    private func isBlue(_ p: RenderedImage.Pixel) -> Bool {
        p.red <= 3 && p.green <= 3 && p.blue >= 252
    }

    /// The blue of the picture with the dark line of the region over it: 255 less 42 percent is
    /// about 148, and it is half dark besides, where the picture is dimmed.
    private func isDark(_ p: RenderedImage.Pixel) -> Bool {
        p.alpha == 255 && p.red <= 3 && p.green <= 3 && p.blue >= 40 && p.blue <= 110
    }

    /// The palette's green, give or take a few levels of rounding.
    private func isGreen(_ p: RenderedImage.Pixel) -> Bool {
        abs(Int(p.red) - 52) <= 4 && abs(Int(p.green) - 199) <= 4 && abs(Int(p.blue) - 89) <= 4
    }

    private func draw(
        _ state: EditorState, _ tool: EditorTool, from: CGPoint, to: CGPoint, filled: Bool = false
    ) {
        state.selectTool(tool)
        state.setColor(.green)
        state.setWidth(.medium)
        state.setFilled(filled)
        state.pointerDown(at: from)
        state.pointerDragged(to: to, constrained: false)
        state.pointerUp(at: to, constrained: false)
    }

    /// What the crop tool has chosen: from `from` to `to`.
    private func choose(_ state: EditorState, from: CGPoint, to: CGPoint) {
        state.selectTool(.crop)
        state.pointerDown(at: from)
        state.pointerDragged(to: to, constrained: false)
        state.pointerUp(at: to, constrained: false)
    }

    // MARK: The picture

    @Test("the canvas is the picture with a border: a crop makes it smaller, and an undo larger")
    func size() {
        let state = makeState()
        let view = makeView(state)
        #expect(view.frame.size == CGSize(width: 848, height: 548))

        state.crop(to: Self.cut)
        #expect(view.frame.size == CGSize(width: 348, height: 248))

        state.undo()
        #expect(view.frame.size == CGSize(width: 848, height: 548))

        state.redo()
        #expect(view.frame.size == CGSize(width: 348, height: 248))
    }

    @Test("a canvas made for a picture that is cut already is as large as the picture")
    func madeForTheCut() {
        let state = makeState()
        state.crop(to: Self.cut)

        #expect(makeView(state).frame.size == CGSize(width: 348, height: 248))
    }

    @Test("only the picture is drawn, at the corner of the border, and the border stays empty")
    func onlyThePicture() throws {
        let state = makeState()
        let view = makeView(state)
        state.crop(to: Self.cut)

        let image = try render(view)
        #expect(image.width == 348 && image.height == 248)
        // The screenshot is red up to x = 400, which is 100 points from the left of the picture.
        #expect(isRed(image.pixel(column: 24, row: 24)))
        #expect(isRed(image.pixel(column: 24 + 99, row: 24 + 100)))
        #expect(isBlue(image.pixel(column: 24 + 100, row: 24 + 100)))
        #expect(isBlue(image.pixel(column: 24 + 299, row: 24 + 199)))
        // The screenshot goes on beyond the picture, and none of it is in the border.
        for (column, row) in [
            (3, 3), (344, 3), (3, 244), (344, 244), (174, 3), (3, 124), (174, 244), (344, 124),
            (23, 124), (324, 124), (174, 23), (174, 224),
        ] {
            #expect(image.pixel(column: column, row: row).alpha == 0, "(\(column), \(row))")
        }
    }

    @Test("after an undo the whole screenshot is drawn again")
    func undoDrawsTheWhole() throws {
        let state = makeState()
        let view = makeView(state)
        state.crop(to: Self.cut)
        state.undo()

        let image = try render(view)
        #expect(image.width == 848 && image.height == 548)
        #expect(isRed(pixel(image, 10, 10, in: Self.whole)))
        #expect(isBlue(pixel(image, 790, 490, in: Self.whole)))
    }

    // MARK: Annotations

    @Test("an annotation is where it is on the screenshot, not where it is on the picture")
    func annotationsStay() throws {
        let state = makeState()
        draw(
            state, .rectangle, from: CGPoint(x: 350, y: 150), to: CGPoint(x: 450, y: 250),
            filled: true)
        state.selectTool(.crop)
        let view = makeView(state)
        state.crop(to: Self.cut)

        let image = try render(view)
        // The middle of the rectangle, (400, 200), is 100 points from the corner of the picture
        // across and down, and the border is 24 more.
        #expect(isGreen(image.pixel(column: 124, row: 124)))
        #expect(isGreen(pixel(image, 351, 151, in: Self.cut)))
        #expect(isRed(pixel(image, 320, 120, in: Self.cut)))
    }

    @Test(
        "an annotation that reaches out of the picture is cut at its edge, not drawn in the border")
    func cutAtTheEdge() throws {
        let state = makeState()
        draw(
            state, .rectangle, from: CGPoint(x: 250, y: 50), to: CGPoint(x: 350, y: 150),
            filled: true)
        state.selectTool(.crop)
        let view = makeView(state)
        state.crop(to: Self.cut)

        let image = try render(view)
        #expect(isGreen(pixel(image, 310, 110, in: Self.cut)))
        // The rectangle is also at (290, 110) and at (310, 90) of the screenshot: the border of
        // the canvas, which has nothing in it.
        #expect(pixel(image, 290, 110, in: Self.cut).alpha == 0)
        #expect(pixel(image, 310, 90, in: Self.cut).alpha == 0)
    }

    @Test("the dark of a spotlight is over the picture, and not over the border")
    func spotlight() throws {
        let state = makeState()
        draw(state, .spotlight, from: CGPoint(x: 320, y: 120), to: CGPoint(x: 380, y: 180))
        state.selectTool(.crop)
        let view = makeView(state)
        state.crop(to: Self.cut)

        let image = try render(view)
        // Far from the hole the blue is 55 percent dark: 255 less 55 percent is 115.
        let dark = pixel(image, 550, 250, in: Self.cut)
        #expect(dark.alpha == 255 && dark.red <= 3 && abs(Int(dark.blue) - 115) <= 3)
        #expect(image.pixel(column: 14, row: 100).alpha == 0)
        #expect(image.pixel(column: 100, row: 14).alpha == 0)
    }

    @Test("the frame of a selected annotation at the edge of the picture reaches into the border")
    func handlesInTheBorder() throws {
        let state = makeState()
        draw(state, .rectangle, from: CGPoint(x: 300, y: 100), to: CGPoint(x: 400, y: 200))
        let view = makeView(state)
        state.crop(to: Self.cut)
        #expect(state.selection != nil)

        let image = try render(view)
        // The rectangle is at the corner of the picture, its line sticks out 2 points, and the
        // frame is 4 points further out: 6 points into the border, where the disc on the corner
        // is, in the middle of the 24 points there.
        #expect(image.pixel(column: 18, row: 18).isWhite)
        #expect(image.pixel(column: 17, row: 17).isWhite)
        #expect(image.pixel(column: 18, row: 17).isWhite)
        #expect(image.pixel(column: 17, row: 18).isWhite)
        // And its frame runs through the border, which has nothing else in it.
        #expect(image.pixel(column: 18, row: 60).alpha > 0)
        #expect(image.pixel(column: 60, row: 18).alpha > 0)
        #expect(image.pixel(column: 5, row: 60).alpha == 0)
    }

    // MARK: What the crop tool has chosen

    @Test(
        "outside the choice the picture is dark, inside it is not, and there is a line and handles")
    func choice() throws {
        let state = makeState()
        let view = makeView(state)
        choose(state, from: CGPoint(x: 400, y: 200), to: CGPoint(x: 600, y: 350))
        #expect(state.cropSelection == CGRect(x: 400, y: 200, width: 200, height: 150))

        let image = try render(view)
        // Inside it the screenshot is as it is, and outside it half dark: 255 less half is 128.
        #expect(isBlue(pixel(image, 500, 275, in: Self.whole)))
        let outside = pixel(image, 100, 100, in: Self.whole)
        #expect(outside.alpha == 255 && abs(Int(outside.red) - 128) <= 2)
        #expect(outside.green <= 2 && outside.blue <= 2)
        let beside = pixel(image, 700, 275, in: Self.whole)
        #expect(beside.alpha == 255 && beside.red <= 2 && abs(Int(beside.blue) - 128) <= 2)
        // A white line along the edges, between the marks, one point outside the choice: it is not
        // over what the choice has. The picture is not as it was just inside it, and the line has
        // a dark one outside it, which is darker than the picture is there.
        for (x, y) in [(600, 230), (450, 350), (399, 230), (450, 199)] {
            #expect(pixel(image, CGFloat(x), CGFloat(y), in: Self.whole).isWhite, "(\(x), \(y))")
        }
        #expect(isBlue(pixel(image, 599, 230, in: Self.whole)))
        #expect(isDark(pixel(image, 601, 230, in: Self.whole)))
        #expect(isDark(pixel(image, 450, 351, in: Self.whole)))
        // A bracket on each corner and a bar on each edge, outside the choice, white, as those of
        // a capture are: the corners of the brackets are 3 by 3 points, and the bars are 3 points
        // thick and 22 long.
        for (x, y) in [
            (398, 198), (601, 198), (601, 351), (398, 351), (500, 198), (601, 275), (500, 351),
            (398, 275),
        ] {
            #expect(pixel(image, CGFloat(x), CGFloat(y), in: Self.whole).isWhite, "(\(x), \(y))")
        }
        // The marks do not cover the picture: the corner of the choice is as it is.
        #expect(isBlue(pixel(image, 401, 201, in: Self.whole)))
        // The border is no part of the picture: the dark does not reach it.
        #expect(image.pixel(column: 5, row: 5).alpha == 0)
        #expect(image.pixel(column: 23, row: 100).alpha == 0)
    }

    @Test("with Increase Contrast the white line of the choice is two points, and the dark one too")
    func increasedContrast() throws {
        let state = makeState()
        let view = makeView(state)
        view.chromeStyle = {
            ChromePainter.Style(accent: NSColor.controlAccentColor.cgColor, increasesContrast: true)
        }
        choose(state, from: CGPoint(x: 400, y: 200), to: CGPoint(x: 600, y: 350))

        let image = try render(view)
        // The right side, between the marks: white at x = 600 and 601, then the dark line at
        // 602 and 603, which is 80 percent black over the half dark picture, where the usual one
        // is 42 percent: the blue of 128 is left with about 26.
        for x in [600, 601] {
            #expect(pixel(image, CGFloat(x), 230, in: Self.whole).isWhite, "x = \(x)")
        }
        for x in [602, 603] {
            let line = pixel(image, CGFloat(x), 230, in: Self.whole)
            #expect(line.alpha == 255 && line.red <= 3 && line.green <= 3, "x = \(x)")
            #expect(line.blue >= 15 && line.blue <= 40, "x = \(x)")
        }
        // Beyond the dark line, the picture is as it is dimmed.
        let beyond = pixel(image, 604, 230, in: Self.whole)
        #expect(beyond.alpha == 255 && beyond.red <= 3 && abs(Int(beyond.blue) - 128) <= 2)
    }

    @Test("with the crop tool and nothing chosen, the picture is as it is")
    func noChoice() throws {
        let state = makeState()
        state.selectTool(.crop)

        let image = try render(makeView(state))
        #expect(isRed(pixel(image, 100, 100, in: Self.whole)))
        #expect(isBlue(pixel(image, 700, 400, in: Self.whole)))
    }

    @Test("a choice that is given up leaves no dark behind")
    func choiceGivenUp() throws {
        let state = makeState()
        let view = makeView(state)
        choose(state, from: CGPoint(x: 400, y: 200), to: CGPoint(x: 600, y: 350))
        state.cancelCrop()

        let image = try render(view)
        #expect(isRed(pixel(image, 100, 100, in: Self.whole)))
        #expect(!pixel(image, 400, 200, in: Self.whole).isWhite)
    }

    @Test("the watermark follows the pending choice and hidden annotations reappear dimmed")
    func recropPreview() throws {
        let state = makeState()
        draw(
            state, .rectangle, from: CGPoint(x: 20, y: 20), to: CGPoint(x: 90, y: 90), filled: true)
        state.watermarkTextLive("X")
        state.endWatermarkText()
        state.setWatermarkColor(.white)
        state.setWatermarkOpacity(100)
        state.crop(to: Self.cut)
        let view = makeView(state)
        choose(state, from: CGPoint(x: 100, y: 120), to: CGPoint(x: 300, y: 240))
        let image = try render(view)
        #expect(state.crop == Self.cut)
        let mark = pixel(image, 50, 50, in: Self.whole)
        #expect(mark.green > 85 && mark.green < 115 && mark.red < 40)
        let white = (197...203).contains { x in
            (177...183).contains { y in
                pixel(image, CGFloat(x), CGFloat(y), in: Self.whole).isWhite
            }
        }
        #expect(white)
        state.cancelCrop()
        #expect(view.bounds.size == CGSize(width: 348, height: 248))
    }

    @Test("reopening a crop draws the previous choice over the full image")
    func choiceInTheCut() throws {
        let state = makeState()
        let view = makeView(state)
        state.crop(to: Self.cut)
        state.selectTool(.crop)
        #expect(state.cropSelection == Self.cut)

        let image = try render(view)
        #expect(image.width == 848 && image.height == 548)
        #expect(isRed(pixel(image, 380, 200, in: Self.whole)))
        let outside = pixel(image, 120, 120, in: Self.whole)
        #expect(outside.alpha == 255 && abs(Int(outside.red) - 128) <= 2)
        // The marks are where the choice is on the picture.
        for (x, y) in [(298, 98), (601, 98), (601, 301), (298, 301), (450, 98), (601, 200)] {
            #expect(pixel(image, CGFloat(x), CGFloat(y), in: Self.whole).isWhite, "(\(x), \(y))")
        }
        // And the border has nothing in it.
        #expect(image.pixel(column: 5, row: 5).alpha == 0)
        #expect(image.pixel(column: 23, row: 124).alpha == 0)
        #expect(image.pixel(column: 824, row: 124).alpha == 0)
    }

    // MARK: What is drawn again

    @Test("when the choice appears or goes, the part that is drawn again is all of the picture")
    func dirtyRectOfTheEnds() throws {
        let choice = CGRect(x: 100, y: 100, width: 200, height: 100)

        // The dark comes over all of the picture, and the marks of an edge reach out of it: 12
        // points of room at 100%, which is a bracket that is thicker under the mouse, its dark
        // line, the line of the choice, and a soft edge.
        let begins = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: nil, to: choice, picture: Self.whole, magnification: 1))
        #expect(begins == CGRect(x: 12, y: 12, width: 824, height: 524))

        let ends = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: choice, to: nil, picture: Self.whole, magnification: 1))
        #expect(ends == begins)

        // In a picture that is cut it is the picture, on the canvas of the picture.
        let inTheCut = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: nil, to: choice, picture: Self.cut, magnification: 1))
        #expect(inTheCut == CGRect(x: 12, y: 12, width: 324, height: 224))
    }

    @Test("when the choice moves, the part that is drawn again is what the two of them reach")
    func dirtyRectOfAMove() throws {
        let before = CGRect(x: 100, y: 100, width: 200, height: 100)
        let after = CGRect(x: 120, y: 90, width: 200, height: 100)

        let rect = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: before, to: after, picture: Self.whole, magnification: 1))
        // From (100, 90) to (320, 200) of the image, 24 in, and 12 round.
        #expect(rect == CGRect(x: 112, y: 102, width: 244, height: 134))
    }

    @Test("the room round the choice is as large on the screen at every zoom")
    func dirtyRectRoom() throws {
        let before = CGRect(x: 100, y: 100, width: 200, height: 100)
        let after = CGRect(x: 120, y: 100, width: 200, height: 100)

        let atOne = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: before, to: after, picture: Self.whole, magnification: 1))
        let atHalf = try #require(
            EditorCanvasView.cropSelectionDirtyRect(
                from: before, to: after, picture: Self.whole, magnification: 0.5))
        #expect(atOne == CGRect(x: 112, y: 112, width: 244, height: 124))
        #expect(atHalf == CGRect(x: 100, y: 100, width: 268, height: 148))
    }

    @Test("a choice that does not change is nothing to draw again")
    func dirtyRectOfNothing() {
        let choice = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(
            EditorCanvasView.cropSelectionDirtyRect(
                from: choice, to: choice, picture: Self.whole, magnification: 1) == nil)
        #expect(
            EditorCanvasView.cropSelectionDirtyRect(
                from: nil, to: nil, picture: Self.whole, magnification: 1) == nil)
    }

    @Test("the draft of a drawing is drawn again where it is on the picture")
    func draftOnTheCut() throws {
        let state = makeState()
        let view = makeView(state)
        state.crop(to: Self.cut)
        // The part of the canvas that is drawn again is in the points of the canvas, which has its
        // corner where the corner of the picture is: it is not where the same points are on the
        // canvas of the whole screenshot.
        let rect = try #require(
            view.draftDirtyRect(
                EditorState.DraftChange(
                    before: nil,
                    after: Annotation(
                        id: 1, kind: .rectangle, start: CGPoint(x: 350, y: 150),
                        end: CGPoint(x: 400, y: 200), style: AnnotationStyle()))))

        #expect(rect.minX >= 24 + 50 - 10 && rect.minX < 24 + 50)
        #expect(rect.minY >= 24 + 50 - 10 && rect.minY < 24 + 50)
        #expect(rect.maxX > 24 + 100 && rect.maxX <= 24 + 100 + 10)
    }

    // MARK: Accessibility and text

    @Test("VoiceOver hears the size of the picture in pixels, not the size of the screenshot")
    func accessibility() {
        let state = makeState(pixelScale: 2)
        let view = makeView(state, scale: 2)
        func expected(_ width: Int, _ height: Int) -> String {
            EditorText.canvasAccessibilityLabel(
                pixelWidth: width, pixelHeight: height, annotationCount: 0)
        }
        // 800 × 500 points at 2 pixels to the point.
        #expect(view.accessibilityLabel() == expected(1600, 1000))

        state.crop(to: Self.cut)

        // 300 × 200 points of it.
        #expect(view.accessibilityLabel() == expected(600, 400))
    }

    @Test("the text view of a text that is typed is over the text, wherever the picture is")
    func textView() throws {
        let state = makeState()
        let view = makeView(state)
        state.crop(to: Self.cut)
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 350, y: 150))

        let textView = try #require(view.subviews.compactMap { $0 as? EditorTextView }.first)
        let box = try #require(state.textEditing).annotation.box
        // The text is at (350, 150) of the screenshot, which is 50 and 50 from the picture.
        #expect(textView.frame == box.offsetBy(dx: 24 - 300, dy: 24 - 100))
    }
}
