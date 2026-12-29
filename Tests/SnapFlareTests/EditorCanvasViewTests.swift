import AppKit
import Testing

@testable import SnapFlare

/// The picture of the canvas, drawn onto a synthetic screenshot: red on the left half, blue on
/// the right half, 800 × 500 points. No window or screen is involved, so what the scroll view and
/// the real window do with it is for L4, and so is that the canvas draws again when the state
/// changes: a view in no window never needs display.
@MainActor
@Suite("EditorCanvasView")
struct EditorCanvasViewTests {
    private static let padding = EditorGeometry.canvasPadding
    private static let imageSize = CGSize(width: 800, height: 500)

    private func makeState() -> EditorState {
        EditorState(
            imageSize: Self.imageSize, viewport: CGSize(width: 900, height: 600))
    }

    /// Counts the pictures of mosaics it is asked for, and makes them as the app does.
    private final class PictureCounter {
        private(set) var count = 0

        func make(
            _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, _ scale: CGFloat
        ) -> CGImage? {
            count += 1
            return MosaicPicture.make(from: image, effect: effect, strength: strength, scale: scale)
        }
    }

    private func makeView(
        _ state: EditorState, scale: CGFloat = 1, makePicture: MosaicEffects.PictureMaker? = nil
    ) -> EditorCanvasView {
        let shot = Shot(
            image: TestImages.redBlue(
                width: Int(Self.imageSize.width * scale), height: Int(Self.imageSize.height * scale)
            ),
            scale: scale)
        let mosaics = makePicture.map { MosaicEffects(shot: shot, makePicture: $0) }
        let view = EditorCanvasView(shot: shot, state: state, mosaics: mosaics)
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

    /// The pixel of the canvas for a point of the image.
    private func pixel(
        _ image: RenderedImage, _ x: CGFloat, _ y: CGFloat
    ) -> RenderedImage.Pixel {
        image.pixel(column: Int(x + Self.padding), row: Int(y + Self.padding))
    }

    private func isRed(_ p: RenderedImage.Pixel) -> Bool {
        p.red >= 252 && p.green <= 3 && p.blue <= 3
    }

    private func isBlue(_ p: RenderedImage.Pixel) -> Bool {
        p.red <= 3 && p.green <= 3 && p.blue >= 252
    }

    /// The palette's green, give or take a few levels of rounding.
    private func isGreen(_ p: RenderedImage.Pixel) -> Bool {
        abs(Int(p.red) - 52) <= 4 && abs(Int(p.green) - 199) <= 4 && abs(Int(p.blue) - 89) <= 4
    }

    private func draw(
        _ state: EditorState, _ tool: EditorTool, from: CGPoint, to: CGPoint,
        color: AnnotationColor = .green, width: AnnotationWidth = .medium, filled: Bool = false
    ) {
        state.selectTool(tool)
        state.setColor(color)
        state.setWidth(width)
        state.setFilled(filled)
        state.pointerDown(at: from)
        state.pointerDragged(to: to, constrained: false)
        state.pointerUp(at: to, constrained: false)
    }

    // MARK: The picture

    @Test("the canvas is the image with a border of 24 points, and the image is not stretched")
    func size() throws {
        let view = makeView(makeState())
        #expect(view.frame.size == CGSize(width: 848, height: 548))
        #expect(view.isFlipped)

        let image = try render(view)
        #expect(isRed(pixel(image, 10, 10)))
        #expect(isRed(pixel(image, 399, 490)))
        #expect(isBlue(pixel(image, 400, 10)))
        #expect(isBlue(pixel(image, 789, 490)))
    }

    @Test("the border is left empty for the page behind it, and the image has no frame of its own")
    func border() throws {
        let view = makeView(makeState())
        // The color of the page is painted behind the canvas by the scroll view, translucent as it
        // is, so the canvas must not paint it again.
        #expect(!view.isOpaque)

        let image = try render(view)
        for (column, row) in [
            (3, 3), (844, 3), (3, 544), (844, 544), (400, 3), (3, 300), (400, 544), (844, 300),
        ] {
            #expect(image.pixel(column: column, row: row).alpha == 0)
        }
        // The first and the last pixel of the image are the image itself.
        #expect(isRed(image.pixel(column: 24, row: 24)))
        #expect(isBlue(image.pixel(column: 847 - 24, row: 547 - 24)))
        #expect(image.pixel(column: 24, row: 24).alpha == 255)
        // And the pixel just outside is the border again.
        #expect(image.pixel(column: 23, row: 24).alpha == 0)
        #expect(image.pixel(column: 24, row: 23).alpha == 0)
    }

    @Test("a screenshot of a Retina display is drawn the same size in points")
    func retina() throws {
        let view = makeView(makeState(), scale: 2)
        #expect(view.frame.size == CGSize(width: 848, height: 548))
        let image = try render(view)
        #expect(isRed(pixel(image, 10, 10)))
        #expect(isBlue(pixel(image, 789, 490)))
    }

    // MARK: Annotations

    @Test("an annotation is drawn where it is, past the border")
    func annotation() throws {
        let state = makeState()
        draw(
            state, .ellipse, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200),
            filled: true)
        state.selectTool(.select)

        let image = try render(makeView(state))
        #expect(isGreen(pixel(image, 200, 150)))
        #expect(isRed(pixel(image, 60, 150)))
        #expect(isBlue(pixel(image, 500, 150)))
    }

    @Test("what sticks out of the image is not drawn, as in the picture that is saved")
    func clippedToTheImage() throws {
        let state = makeState()
        // A thick outline on the edge of the image: half of it would be in the border.
        draw(
            state, .rectangle, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 100),
            width: .thick)
        state.selectTool(.select)

        let image = try render(makeView(state))
        #expect(isGreen(pixel(image, 2, 50)))
        let outside = image.pixel(column: 24 - 2, row: 24 + 50)
        let corner = image.pixel(column: 3, row: 3)
        #expect(outside.red == corner.red && outside.green == corner.green)
        #expect(outside.blue == corner.blue)
    }

    @Test("what is being drawn shows while the mouse is down")
    func draft() throws {
        let state = makeState()
        state.selectTool(.ellipse)
        state.setFilled(true)
        state.setColor(.green)
        state.pointerDown(at: CGPoint(x: 100, y: 100))
        state.pointerDragged(to: CGPoint(x: 300, y: 200), constrained: false)
        #expect(state.draft != nil)

        let image = try render(makeView(state))
        #expect(isGreen(pixel(image, 200, 150)))
    }

    @Test("a pen stroke is drawn along the path of the mouse, also while the mouse is down")
    func pen() throws {
        let state = makeState()
        state.selectTool(.pen)
        state.setColor(.green)
        state.pointerDown(at: CGPoint(x: 100, y: 100))
        state.pointerDragged(to: CGPoint(x: 200, y: 100), constrained: false)
        state.pointerDragged(to: CGPoint(x: 200, y: 200), constrained: false)
        #expect(state.draft != nil)

        let image = try render(makeView(state))
        #expect(isGreen(pixel(image, 150, 100)))
        #expect(isGreen(pixel(image, 200, 150)))
        // The line is 4 points wide: the next one out is the screenshot.
        #expect(isRed(pixel(image, 150, 104)))
        #expect(isRed(pixel(image, 150, 96)))
        #expect(isRed(pixel(image, 160, 150)))
    }

    @Test("what is being drawn with the mosaic shows its effect while the mouse is down")
    func mosaicDraft() throws {
        let state = makeState()
        state.selectTool(.mosaic)
        state.pointerDown(at: CGPoint(x: 300, y: 250))
        state.pointerDragged(to: CGPoint(x: 500, y: 250), constrained: false)
        #expect(state.draft != nil)

        let image = try render(makeView(state))
        // The line between red and blue is in the middle of a block, which is half of each.
        let mixed = pixel(image, 400, 250)
        #expect(abs(Int(mixed.red) - 128) <= 8 && abs(Int(mixed.blue) - 128) <= 8)
        #expect(mixed.green <= 3)
        // Outside the stroke the screenshot is as it was.
        #expect(isRed(pixel(image, 390, 200)))
        #expect(isBlue(pixel(image, 410, 300)))
    }

    @Test("a mosaic hides what is under it, an arrow below it too, and not what is above it")
    func mosaicHidesWhatIsBelow() throws {
        let state = makeState()
        draw(state, .arrow, from: CGPoint(x: 100, y: 250), to: CGPoint(x: 700, y: 250))
        draw(state, .mosaic, from: CGPoint(x: 250, y: 250), to: CGPoint(x: 450, y: 250))
        draw(
            state, .rectangle, from: CGPoint(x: 330, y: 200), to: CGPoint(x: 370, y: 300),
            width: .thick)
        state.selectTool(.select)

        let image = try render(makeView(state))
        // The arrow is a line of 4 points in blocks of 12: only a few pixels of a block are green.
        let hidden = pixel(image, 280, 250)
        #expect(!isGreen(hidden) && !isRed(hidden) && !isBlue(hidden))
        #expect(isGreen(pixel(image, 150, 250)))
        #expect(isGreen(pixel(image, 600, 250)))
        // The rectangle is above the mosaic: its outline is green, whole.
        #expect(isGreen(pixel(image, 330, 240)))
    }

    @Test("the picture of a mosaic is made once, while its stroke grows and after")
    func mosaicIsMadeOnce() throws {
        let counter = PictureCounter()
        let state = makeState()
        let view = makeView(state, makePicture: counter.make)

        state.selectTool(.mosaic)
        state.pointerDown(at: CGPoint(x: 300, y: 250))
        for x in stride(from: 320, through: 500, by: 20) {
            state.pointerDragged(to: CGPoint(x: CGFloat(x), y: 250), constrained: false)
            _ = try render(view)
        }
        #expect(counter.count == 1)
        state.pointerUp(at: CGPoint(x: 500, y: 250), constrained: false)
        _ = try render(view)
        #expect(counter.count == 1)

        // Moving it, and drawing on top of it, change nothing that it is made from.
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 400, y: 250))
        state.pointerDragged(to: CGPoint(x: 400, y: 280), constrained: false)
        _ = try render(view)
        state.pointerUp(at: CGPoint(x: 400, y: 280), constrained: false)
        draw(state, .arrow, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 100))
        _ = try render(view)
        #expect(counter.count == 1)

        // Its effect does.
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 400, y: 280))
        state.pointerUp(at: CGPoint(x: 400, y: 280), constrained: false)
        state.setEffect(.blur)
        _ = try render(view)
        #expect(counter.count == 2)
    }

    @Test("a mosaic is made again when something under it changes, and not when it is let go")
    func mosaicFollowsWhatIsBelow() throws {
        let counter = PictureCounter()
        let state = makeState()
        let view = makeView(state, makePicture: counter.make)
        draw(state, .arrow, from: CGPoint(x: 100, y: 250), to: CGPoint(x: 700, y: 250))
        draw(state, .mosaic, from: CGPoint(x: 250, y: 250), to: CGPoint(x: 450, y: 250))
        state.selectTool(.select)
        _ = try render(view)
        #expect(counter.count == 1)

        // The arrow is under the mosaic: dragging it makes the mosaic again for each frame.
        state.pointerDown(at: CGPoint(x: 150, y: 250))
        state.pointerDragged(to: CGPoint(x: 150, y: 260), constrained: false)
        _ = try render(view)
        #expect(counter.count == 2)
        state.pointerDragged(to: CGPoint(x: 150, y: 270), constrained: false)
        _ = try render(view)
        #expect(counter.count == 3)
        state.pointerUp(at: CGPoint(x: 150, y: 270), constrained: false)
        _ = try render(view)
        #expect(counter.count == 3)

        // A mosaic that is deleted lets go of its picture, so bringing it back makes it again.
        state.pointerDown(at: CGPoint(x: 350, y: 250))
        state.pointerUp(at: CGPoint(x: 350, y: 250), constrained: false)
        state.deleteSelection()
        _ = try render(view)
        state.undo()
        _ = try render(view)
        #expect(counter.count == 4)
    }

    @Test("typing a text does not make a mosaic again, even when the box grows over it")
    func typingDoesNotRemakeAMosaic() throws {
        let counter = PictureCounter()
        let state = makeState()
        let view = makeView(state, makePicture: counter.make)
        draw(state, .arrow, from: CGPoint(x: 100, y: 250), to: CGPoint(x: 700, y: 250))
        draw(state, .mosaic, from: CGPoint(x: 250, y: 250), to: CGPoint(x: 450, y: 250))
        _ = try render(view)
        #expect(counter.count == 1)

        // A new text: the draft is only the background, drawn after every annotation, so nothing
        // that a mosaic is made from changes as the words grow (ADR-021 decision 8).
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 300, y: 200))
        for length in 1...20 {
            state.textChanged(to: String(repeating: "W", count: length))
            _ = try render(view)
        }
        #expect(counter.count == 1)
        #expect(state.isEditingText)
        state.endTextEditing()
        _ = try render(view)
        #expect(counter.count == 1)

        // A text drawn first, then covered by a mosaic: editing it again takes it out of the list
        // once (the mosaic is made again that once), and the keys after that leave it alone.
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 300, y: 240))
        state.textChanged(to: "under")
        state.endTextEditing()
        draw(state, .mosaic, from: CGPoint(x: 250, y: 240), to: CGPoint(x: 450, y: 240))
        _ = try render(view)
        let afterCover = counter.count

        let under = try #require(state.annotations.first { $0.kind == .text })
        state.selectTool(.text)
        state.pointerDown(at: under.box.origin)
        #expect(state.isEditingText)
        _ = try render(view)
        #expect(counter.count == afterCover + 1)

        for length in 1...10 {
            state.textChanged(to: String(repeating: "u", count: length))
            _ = try render(view)
        }
        #expect(counter.count == afterCover + 1)
    }

    // MARK: Regions of the automatic mosaic

    /// The canvas as AppKit's geometry has it, for `RenderedImage.differences`: the whole of it.
    private var wholeCanvas: CGRect {
        CGRect(x: 0, y: 0, width: 800 + 2 * Self.padding, height: 500 + 2 * Self.padding)
    }

    /// A region over the red half, from (100, 100) to (300, 140), put on as detection does.
    private func stateWithRegion() -> EditorState {
        let state = makeState()
        state.addAutoRegions([CGRect(x: 100, y: 100, width: 200, height: 40)])
        return state
    }

    /// The same region after the user has had a hand in it: it looks as it did, and is not
    /// automatic any more. Nothing is selected.
    private func stateWithTouchedRegion() -> EditorState {
        let state = stateWithRegion()
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 200, y: 120))
        state.pointerUp(at: CGPoint(x: 200, y: 120), constrained: false)
        state.setEffect(.blur)
        state.setEffect(.pixelate)
        state.escape()
        #expect(state.annotations.first?.isAuto == false)
        #expect(state.selection == nil)
        return state
    }

    @Test("a region that nobody touched has a dashed line round it, and the inside is the picture")
    func autoRegionHasMarks() throws {
        let auto = try render(makeView(stateWithRegion()))
        let touched = try render(makeView(stateWithTouchedRegion()))

        // Along the 480 points of the edge of the box the two pictures differ.
        #expect(auto.differences(from: touched, in: wholeCanvas) > 200)
        let top = (100...300).map { pixel(auto, CGFloat($0), 100) }
        #expect(top.filter { !isRed($0) }.count > 50)
        let left = (100...140).map { pixel(auto, 100, CGFloat($0)) }
        #expect(left.filter { !isRed($0) }.count > 15)
        // It is dashed, with a light line under the dashes: the lightness changes along the edge,
        // over and over.
        let greens = top.map { Int($0.green) }
        #expect(zip(greens, greens.dropFirst()).filter { abs($0 - $1) > 30 }.count > 20)

        // Inside the box, and everywhere else, they do not: the line is all there is.
        let inside = CGRect(
            x: Self.padding + 104, y: 500 + Self.padding - 136, width: 192, height: 32)
        #expect(auto.differences(from: touched, in: inside) == 0)
        #expect(isRed(pixel(auto, 200, 120)))
        #expect(isRed(pixel(auto, 200, 160)))
        #expect(isRed(pixel(auto, 60, 120)))
    }

    @Test("the line is as thin on the screen at every zoom: less of a point when zoomed in")
    func marksAreThinOnTheScreen() throws {
        /// How light the line is on the edge row of the box, away from the corners: the thinner it
        /// is, the less of the pixel it covers.
        func brightest(zoom: CGFloat) throws -> Int {
            let state = stateWithRegion()
            state.userZoomed(to: zoom)
            let image = try render(makeView(state))
            return (110...290).map { Int(pixel(image, CGFloat($0), 100).green) }.max() ?? 0
        }

        let zoomedOut = try brightest(zoom: 0.5)
        let atOne = try brightest(zoom: 1)
        let zoomedIn = try brightest(zoom: 2)
        #expect(zoomedOut > atOne + 20, "\(zoomedOut) \(atOne)")
        #expect(atOne > zoomedIn + 20, "\(atOne) \(zoomedIn)")
    }

    @Test("the line is not drawn outside the image, as with every annotation")
    func marksAreClippedToTheImage() throws {
        let state = makeState()
        state.addAutoRegions([CGRect(x: 0, y: 100, width: 100, height: 40)])
        let image = try render(makeView(state))

        // The line is on the edge of the box, which is the edge of the image: half of it would be
        // in the border, which stays empty.
        #expect(image.pixel(column: 23, row: 24 + 120).alpha == 0)
        #expect(image.pixel(column: 22, row: 24 + 120).alpha == 0)
        // And the half that is in the image is there.
        #expect(!isRed(pixel(image, 0, 120)))
    }

    @Test("a region that the user has touched has no line round it")
    func touchedRegionHasNone() throws {
        let image = try render(makeView(stateWithTouchedRegion()))
        #expect((100...300).allSatisfy { isRed(pixel(image, CGFloat($0), 100)) })
        #expect((100...300).allSatisfy { isRed(pixel(image, CGFloat($0), 140)) })
        #expect((100...140).allSatisfy { isRed(pixel(image, 100, CGFloat($0))) })
        #expect((100...140).allSatisfy { isRed(pixel(image, 300, CGFloat($0))) })
    }

    @Test("the dashed line is for the screen: what is saved has none, whoever made the region")
    func marksAreNotSaved() throws {
        let shot = Shot(
            image: TestImages.redBlue(
                width: Int(Self.imageSize.width), height: Int(Self.imageSize.height)),
            scale: 1)
        var region = Annotation(
            id: 1, kind: .region, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 300, y: 140),
            style: EditorState.autoRegionStyle, isAuto: true)
        let saved = RenderedImage(try #require(Renderer.render(shot, annotations: [region])).image)
        region.isAuto = false
        let other = RenderedImage(try #require(Renderer.render(shot, annotations: [region])).image)

        #expect((100...300).allSatisfy { isRed(saved.pixel(column: $0, row: 100)) })
        #expect((100...140).allSatisfy { isRed(saved.pixel(column: 100, row: $0)) })
        let everything = CGRect(origin: .zero, size: Self.imageSize)
        #expect(saved.differences(from: other, in: everything) == 0)
    }

    @Test("a region shows the picture under it as pixels, and the picture is as it was outside")
    func regionIsDrawn() throws {
        let state = makeState()
        state.addAutoRegions([CGRect(x: 300, y: 200, width: 200, height: 100)])
        // Blocks of 12 points: the line between red and blue is in the middle of one.
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 400, y: 250))
        state.pointerUp(at: CGPoint(x: 400, y: 250), constrained: false)
        state.setStrength(.medium)
        state.escape()

        let image = try render(makeView(state))
        let mixed = pixel(image, 400, 250)
        #expect(abs(Int(mixed.red) - 128) <= 8 && abs(Int(mixed.blue) - 128) <= 8)
        #expect(mixed.green <= 3)
        #expect(isRed(pixel(image, 290, 250)))
        #expect(isBlue(pixel(image, 510, 250)))
        #expect(isRed(pixel(image, 350, 190)))
    }

    @Test("one picture serves the regions of an effect, and each effect has its own")
    func onePictureForTheRegions() throws {
        let counter = PictureCounter()
        let state = makeState()
        state.addAutoRegions([
            CGRect(x: 100, y: 100, width: 200, height: 40),
            CGRect(x: 100, y: 200, width: 200, height: 40),
        ])
        let view = makeView(state, makePicture: counter.make)
        _ = try render(view)
        #expect(counter.count == 1)

        // Selecting a region and moving it, however far, changes nothing it is made from.
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 200, y: 120))
        for dy in stride(from: 10, through: 100, by: 30) {
            state.pointerDragged(to: CGPoint(x: 200, y: 120 + CGFloat(dy)), constrained: false)
            _ = try render(view)
        }
        state.pointerUp(at: CGPoint(x: 200, y: 220), constrained: false)
        _ = try render(view)
        #expect(counter.count == 1)

        // The moved one is the user's now, and another effect is another picture.
        state.setEffect(.blur)
        _ = try render(view)
        #expect(counter.count == 2)
    }

    @Test("the picture of the regions is let go when none is left, and made again when one is")
    func pictureIsLetGo() throws {
        let counter = PictureCounter()
        let state = stateWithRegion()
        let view = makeView(state, makePicture: counter.make)
        _ = try render(view)
        #expect(counter.count == 1)

        state.clearAutoRegions()
        _ = try render(view)
        state.undo()
        _ = try render(view)
        #expect(counter.count == 2)
        // And it is kept for as long as the region is there.
        _ = try render(view)
        #expect(counter.count == 2)
    }

    // MARK: The selection

    @Test("a stroke that is selected has a thin line along its path, and no frame or handles")
    func strokeHasNoHandles() throws {
        let state = makeState()
        draw(state, .pen, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
        // A stroke is not selected when it is drawn: the selection tool takes hold of it, with a
        // click on its line.
        #expect(state.selection == nil)
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 200, y: 150))
        state.pointerUp(at: CGPoint(x: 200, y: 150), constrained: false)
        #expect(state.selection != nil)

        let image = try render(makeView(state))
        // A rectangle has a disc on each of these, at the corners of its frame and of its box,
        // and on the middle of its edges; the line of the pen is nowhere near them.
        for (x, y) in [
            (300, 100), (100, 200), (200, 100), (200, 200), (100, 150), (300, 150), (94, 94),
            (306, 94), (94, 206), (306, 206), (200, 94), (94, 150),
        ] {
            #expect(!pixel(image, CGFloat(x), CGFloat(y)).isWhite, "(\(x), \(y))")
        }
        // The ends of the line have no disc on them: nothing is white there.
        #expect(!pixel(image, 100, 100).isWhite)
        #expect(!pixel(image, 300, 200).isWhite)
        // The thin line is on the path: the pen went from (100, 100) to (300, 200), so it is at
        // (200, 150), in the color of the accent and not in the green of the stroke.
        let onThePath = [(199, 149), (200, 149), (199, 150), (200, 150), (201, 150), (200, 151)]
            .map { pixel(image, CGFloat($0.0), CGFloat($0.1)) }
        #expect(onThePath.contains { $0.isAccent() })
        // No frame: where the frame of a rectangle would be, the image is as it is.
        #expect(isRed(pixel(image, 94, 150)))
        #expect(isRed(pixel(image, 150, 94)))
    }

    @Test("the selected annotation has a frame, and a white disc on each of its four corners")
    func handles() throws {
        let state = makeState()
        // On half points, so that the one-point line of the frame is the pixels of one row.
        draw(state, .rectangle, from: CGPoint(x: 100.5, y: 100.5), to: CGPoint(x: 300.5, y: 200.5))
        #expect(state.selection != nil)

        let image = try render(makeView(state))
        // The line of the rectangle is 4 points wide, so 2 points stick out of the box, and the
        // frame is 4 points further out: its corners are at (94.5, 94.5) and (306.5, 206.5).
        for (x, y) in [(94, 94), (306, 94), (306, 206), (94, 206)] {
            #expect(pixel(image, CGFloat(x), CGFloat(y)).isWhite, "(\(x), \(y))")
        }
        // The frame is between them, in the accent color, and there is no handle on the edges.
        for (x, y) in [(200, 94), (306, 150), (200, 206), (94, 150)] {
            #expect(pixel(image, CGFloat(x), CGFloat(y)).isAccent(), "(\(x), \(y))")
        }
        // The inside is the image.
        #expect(isRed(pixel(image, 150, 150)))
    }

    @Test("with Increase Contrast the frame is two points wide, and its white edge is solid")
    func increasedContrast() throws {
        let state = makeState()
        draw(state, .rectangle, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
        let view = makeView(state)
        view.chromeStyle = {
            ChromePainter.Style(accent: NSColor.controlAccentColor.cgColor, increasesContrast: true)
        }

        let image = try render(view)
        // The left side of the frame is at x = 94, two points wide: the columns 93 and 94. The
        // edge is a point and a half on each side, and not see-through as the usual one is, so
        // the columns 92 and 95 are all white, over the red of the picture.
        for x in [93, 94] { #expect(pixel(image, CGFloat(x), 150).isAccent(), "x = \(x)") }
        for x in [92, 95] { #expect(pixel(image, CGFloat(x), 150).isWhite, "x = \(x)") }
    }

    @Test("nothing selected, no handles: the outline is all there is")
    func noHandlesWithoutSelection() throws {
        let state = makeState()
        draw(state, .rectangle, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
        state.selectTool(.select)
        #expect(state.selection == nil)

        let image = try render(makeView(state))
        #expect(isGreen(pixel(image, 100, 150)))
        #expect(!pixel(image, 100, 100).isWhite)
        #expect(!pixel(image, 200, 100).isWhite)
    }

    @Test("a canvas that leaves the selection to a layer over it draws no frame and no handles")
    func canvasWithoutTheSelection() throws {
        let state = makeState()
        draw(state, .rectangle, from: CGPoint(x: 100.5, y: 100.5), to: CGPoint(x: 300.5, y: 200.5))
        #expect(state.selection != nil)
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        let view = EditorCanvasView(shot: shot, state: state, drawsSelection: false)
        view.appearance = NSAppearance(named: .aqua)

        let image = try render(view)

        for (x, y) in [(94, 94), (306, 94), (306, 206), (94, 206)] {
            #expect(!pixel(image, CGFloat(x), CGFloat(y)).isWhite, "(\(x), \(y))")
        }
        for (x, y) in [(200, 94), (306, 150), (200, 206), (94, 150)] {
            #expect(!pixel(image, CGFloat(x), CGFloat(y)).isAccent(), "(\(x), \(y))")
        }
        // The annotation is what it is.
        #expect(isGreen(pixel(image, 100.5, 150)))
    }

    @Test("an arrow has three handles: its two ends and its middle (M11.11)")
    func arrowHandles() throws {
        let state = makeState()
        draw(state, .arrow, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 100))

        let image = try render(makeView(state))
        #expect(pixel(image, 100, 100).isWhite)
        #expect(pixel(image, 300, 100).isWhite)
        // While the arrow is straight its middle handle is on the middle of the line.
        #expect(pixel(image, 200, 100).isWhite)
        // A quarter along it is the line itself, with no handle on it: the thin line of the
        // selection is over it, and no white disc.
        #expect(!pixel(image, 150, 100).isWhite)
    }

    @Test("a handle is as large on the screen at every zoom: 8 points, so fewer when zoomed in")
    func handleSizeIsOnTheScreen() throws {
        func whiteRun(zoom: CGFloat) throws -> Int {
            let state = makeState()
            draw(
                state, .rectangle, from: CGPoint(x: 100.5, y: 100.5),
                to: CGPoint(x: 300.5, y: 200.5))
            state.userZoomed(to: zoom)
            let image = try render(makeView(state))
            // The disc is on the corner of the frame: 2 points of the line of the rectangle and
            // 4 points of the screen from the corner of the box, which are as many points of the
            // canvas as the zoom says.
            let row = Int(Self.padding + 100.5 - 2 - 4 / zoom)
            return image.runs(inRow: row) { $0.isWhite }.map(\.count).max() ?? 0
        }

        let atOne = try whiteRun(zoom: 1)
        let atTwo = try whiteRun(zoom: 2)
        let atHalf = try whiteRun(zoom: 0.5)
        // Inside the 8-point disc there is a ring of 1.5 points: 5 points of white at 100% (the
        // edge of it is not quite white).
        #expect((4...6).contains(atOne), "\(atOne)")
        // The canvas has half as many points in the same square at 200%, and twice as many at 50%.
        // A disc of 4 points has hardly a pixel that is white all through, so it is counted with
        // more give.
        #expect(abs(atTwo * 2 - atOne) <= 3, "\(atTwo)")
        #expect(abs(atHalf - atOne * 2) <= 3, "\(atHalf)")
    }

    // MARK: What is drawn again

    private func pen(_ points: [CGPoint]) -> Annotation {
        Annotation(
            id: 1, kind: .pen, start: points[0], end: points[points.count - 1], points: points,
            style: AnnotationStyle())
    }

    @Test(
        "when the draft goes on, the part that is drawn again is its end, in the points of the canvas"
    )
    func dirtyRectOfTheEnd() throws {
        let old = pen([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0)])
        let new = pen([
            CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0), CGPoint(x: 30, y: 5),
        ])
        let rect = try #require(EditorCanvasView.dirtyRect(from: old, to: new, magnification: 1))
        // The end of the line is the box (8, -2, 24, 9), with room for the soft edge of the line:
        // 4 points at 100%. It is moved by the border of the canvas.
        let padding = Self.padding
        #expect(rect == CGRect(x: 4 + padding, y: -6 + padding, width: 32, height: 17))
    }

    @Test("zoomed out a pixel is more than a point, so there is more room round the end")
    func dirtyRectZoomedOut() throws {
        let old = pen([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0)])
        let new = pen([
            CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0), CGPoint(x: 30, y: 5),
        ])
        let atOne = try #require(EditorCanvasView.dirtyRect(from: old, to: new, magnification: 1))
        let atQuarter = try #require(
            EditorCanvasView.dirtyRect(from: old, to: new, magnification: 0.25))
        #expect(atQuarter.width > atOne.width + 8)
        #expect(atQuarter.height > atOne.height + 8)
        #expect(atQuarter.contains(atOne))
    }

    @Test("a draft that did not change draws nothing again")
    func dirtyRectOfNothing() {
        let line = pen([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0)])
        #expect(EditorCanvasView.dirtyRect(from: line, to: line, magnification: 1) == nil)
        #expect(EditorCanvasView.dirtyRect(from: nil, to: nil, magnification: 1) == nil)
    }

    // MARK: Layers

    @Test(
        "the layer that takes the mouse covers the picture, and the picture is what VoiceOver sees")
    func eventLayer() throws {
        let view = makeView(makeState())
        let layer = try #require(view.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        #expect(layer.frame == view.bounds)
        #expect(layer.autoresizingMask == [.width, .height])
        #expect(view.isAccessibilityElement())
        #expect(view.accessibilityRole() == .image)
        #expect(!layer.isAccessibilityElement())
    }

    @Test("VoiceOver hears the size and how many annotations there are")
    func accessibility() {
        let state = makeState()
        let view = makeView(state)
        func expected(_ count: Int) -> String {
            EditorText.canvasAccessibilityLabel(
                pixelWidth: 800, pixelHeight: 500, annotationCount: count)
        }
        #expect(view.accessibilityLabel() == expected(0))
        draw(state, .rectangle, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
        #expect(view.accessibilityLabel() == expected(1))
        #expect(expected(0) != expected(1))
    }
}
