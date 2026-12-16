import AppKit
import Testing

@testable import SnapFlare

/// The canvas with a decoration (F-005, M10.3), drawn onto a synthetic screenshot: red on the left
/// half, blue on the right half, 800 × 500 points, in a window large enough to show it at 100%.
/// No window or screen is involved: what the scroll view and the real window do with it is for
/// L4, and so is that the canvas draws again when the state changes.
@MainActor
@Suite("EditorCanvasDecoration")
struct EditorCanvasDecorationTests {
    private static let padding = EditorGeometry.canvasPadding
    private static let imageSize = CGSize(width: 800, height: 500)

    private func makeState(
        scale: CGFloat = 1, wallpaper: WallpaperState = .notAsked
    ) -> EditorState {
        EditorState(
            imageSize: Self.imageSize, viewport: CGSize(width: 1_400, height: 1_000),
            pixelScale: scale, wallpaper: wallpaper)
    }

    private func makeView(_ state: EditorState, scale: CGFloat = 1) -> EditorCanvasView {
        let shot = Shot(
            image: TestImages.redBlue(
                width: Int(Self.imageSize.width * scale),
                height: Int(Self.imageSize.height * scale)),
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

    /// The pixel of the canvas at a point of the frame, which has the border round it.
    private func pixel(_ image: RenderedImage, inFrame x: CGFloat, _ y: CGFloat)
        -> RenderedImage.Pixel
    {
        image.pixel(column: Int(x + Self.padding), row: Int(y + Self.padding))
    }

    private func isNear(
        _ pixel: RenderedImage.Pixel, _ red: Int, _ green: Int, _ blue: Int, within: Int = 4
    ) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - red) <= within
            && abs(Int(pixel.green) - green) <= within && abs(Int(pixel.blue) - blue) <= within
    }

    /// A decoration that is plain: a color, no corners and no shadow.
    private func decorate(
        _ state: EditorState, _ background: DecorationBackground, margin: Int = 48,
        cornerRadius: Int = 0, shadow: Int = 0
    ) {
        state.setDecorated(true)
        state.setDecorationBackground(background)
        state.setDecorationMargin(margin)
        state.setDecorationCornerRadius(cornerRadius)
        state.setDecorationShadow(shadow)
    }

    // MARK: The size

    @Test("the canvas is as large as the frame with its border, and follows the decoration")
    func size() {
        let state = makeState()
        let view = makeView(state)
        #expect(view.frame.size == CGSize(width: 848, height: 548))
        state.setDecorated(true)
        #expect(view.frame.size == CGSize(width: 944, height: 644))
        state.setDecorationMargin(10)
        #expect(view.frame.size == CGSize(width: 868, height: 568))
        state.setDecorated(false)
        #expect(view.frame.size == CGSize(width: 848, height: 548))
    }

    @Test("a canvas that is made with the decoration on is as large as the frame at once")
    func sizeAtTheStart() {
        let state = makeState()
        state.setDecorated(true)
        #expect(makeView(state).frame.size == CGSize(width: 944, height: 644))
    }

    @Test(
        "the crop tool has the picture without the decoration, and the decoration comes back with the next tool"
    )
    func cropToolSize() {
        let state = makeState()
        let view = makeView(state)
        state.setDecorated(true)
        state.selectTool(.crop)
        #expect(view.frame.size == CGSize(width: 848, height: 548))
        state.selectTool(.arrow)
        #expect(view.frame.size == CGSize(width: 944, height: 644))
    }

    @Test("a crop is the picture, and the canvas is as large as its frame")
    func cropSize() {
        let state = makeState()
        let view = makeView(state)
        state.setDecorated(true)
        state.crop(to: CGRect(x: 100, y: 100, width: 300, height: 200))
        #expect(view.frame.size == CGSize(width: 300 + 96 + 48, height: 200 + 96 + 48))
    }

    // MARK: What is drawn

    @Test("the picture is not stretched or moved by the margin: it is where the frame puts it")
    func pictureIsWhereTheMarginPutsIt() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white))
        let image = try render(view)
        // The picture starts 48 points in from the frame.
        func red(_ p: RenderedImage.Pixel) -> Bool { p.red >= 252 && p.green <= 3 && p.blue <= 3 }
        func blue(_ p: RenderedImage.Pixel) -> Bool { p.red <= 3 && p.green <= 3 && p.blue >= 252 }
        #expect(red(pixel(image, inFrame: 48 + 5, 48 + 5)))
        #expect(red(pixel(image, inFrame: 48 + 399, 48 + 499)))
        #expect(blue(pixel(image, inFrame: 48 + 400, 48 + 5)))
        #expect(blue(pixel(image, inFrame: 48 + 794, 48 + 494)))
        // The margin is the color, up to the picture and no further.
        #expect(isNear(pixel(image, inFrame: 47, 100), 255, 255, 255))
        #expect(isNear(pixel(image, inFrame: 100, 47), 255, 255, 255))
        #expect(isNear(pixel(image, inFrame: 48 + 800 + 1, 100), 255, 255, 255))
        #expect(isNear(pixel(image, inFrame: 100, 48 + 500 + 1), 255, 255, 255))
    }

    @Test("the border of the canvas is left empty, with the decoration as without")
    func borderStaysEmpty() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.charcoal))
        let image = try render(view)
        #expect(image.pixel(column: 5, row: 5).alpha == 0)
        #expect(image.pixel(column: Int(view.bounds.width) - 5, row: 100).alpha == 0)
        #expect(image.pixel(column: 100, row: Int(view.bounds.height) - 5).alpha == 0)
        #expect(isNear(pixel(image, inFrame: 1, 1), 43, 43, 47, within: 1))
    }

    @Test("a plain color is the six of the panel, as the picture that is saved has them")
    func plainColor() throws {
        let state = makeState()
        let view = makeView(state)
        state.setDecorated(true)
        state.setDecorationShadow(0)
        state.setDecorationCornerRadius(0)
        for (solid, red, green, blue) in [
            (DecorationSolid.white, 255, 255, 255), (.silver, 233, 233, 238),
            (.charcoal, 43, 43, 47),
            (.blue, 10, 122, 255), (.orange, 255, 159, 10), (.green, 48, 178, 90),
        ] {
            state.setDecorationBackground(.solid(solid))
            let image = try render(view)
            #expect(isNear(pixel(image, inFrame: 10, 10), red, green, blue, within: 2), "\(solid)")
        }
    }

    @Test("with nothing behind the picture the squares show, light and dark, eight points each")
    func squares() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .transparent)
        let image = try render(view)
        // The first square, at the corner of the frame, is the dark one.
        #expect(isNear(pixel(image, inFrame: 2, 2), 212, 212, 218, within: 2))
        #expect(isNear(pixel(image, inFrame: 10, 2), 241, 241, 244, within: 2))
        #expect(isNear(pixel(image, inFrame: 2, 10), 241, 241, 244, within: 2))
        #expect(isNear(pixel(image, inFrame: 10, 10), 212, 212, 218, within: 2))
        #expect(isNear(pixel(image, inFrame: 18, 18), 212, 212, 218, within: 2))
        // Not in the border, which is empty.
        #expect(image.pixel(column: 5, row: 5).alpha == 0)
    }

    @Test("the squares are as large on the screen at every zoom")
    func squaresAtAnyZoom() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .transparent)
        state.userZoomed(to: 0.5)
        let image = try render(view)
        // The state's zoom is what the canvas goes by when it is in no scroll view: a square is
        // eight points of the screen, which is sixteen points of the canvas at half the size.
        #expect(isNear(pixel(image, inFrame: 2, 2), 212, 212, 218, within: 2))
        #expect(isNear(pixel(image, inFrame: 12, 2), 212, 212, 218, within: 2))
        #expect(isNear(pixel(image, inFrame: 20, 2), 241, 241, 244, within: 2))
    }

    @Test("a color is behind the squares' place: no squares with a background")
    func noSquaresOnAColor() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white))
        let image = try render(view)
        #expect(isNear(pixel(image, inFrame: 2, 2), 255, 255, 255, within: 1))
        #expect(isNear(pixel(image, inFrame: 10, 2), 255, 255, 255, within: 1))
    }

    @Test("a gradient is in the margin, from the first color at the corner to the second")
    func gradient() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .gradient(.indigo))
        let image = try render(view)
        let start = pixel(image, inFrame: 1, 1)
        let end = pixel(image, inFrame: 894, 594)
        // On a frame that is not square the line is cut short of the corners, and the corners are
        // the colors of its ends: the first is a little before the corner, the second after it.
        #expect(abs(Int(start.red) - 91) <= 12 && abs(Int(start.blue) - 239) <= 12)
        #expect(abs(Int(end.red) - 122) <= 12 && abs(Int(end.blue) - 248) <= 12)
    }

    @Test("the corners are round: the screenshot goes on beyond them, and does not show there")
    func roundCorners() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white), cornerRadius: 24)
        let image = try render(view)
        // The corner of the picture is the color of the margin.
        #expect(isNear(pixel(image, inFrame: 48 + 1, 48 + 1), 255, 255, 255, within: 3))
        #expect(isNear(pixel(image, inFrame: 48 + 798, 48 + 498), 255, 255, 255, within: 3))
        // The middle of the edge is the picture.
        #expect(pixel(image, inFrame: 48 + 100, 48 + 1).red >= 250)
    }

    @Test("an annotation is cut where the corner is round")
    func annotationIsCut() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white), cornerRadius: 24)
        state.selectTool(.rectangle)
        state.setColor(.green)
        state.setFilled(true)
        state.pointerDown(at: CGPoint(x: 0, y: 0))
        state.pointerDragged(to: CGPoint(x: 100, y: 100), constrained: false)
        state.pointerUp(at: CGPoint(x: 100, y: 100), constrained: false)
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 700, y: 400))
        state.pointerUp(at: CGPoint(x: 700, y: 400), constrained: false)
        let image = try render(view)
        let corner = pixel(image, inFrame: 48 + 1, 48 + 1)
        #expect(isNear(corner, 255, 255, 255, within: 3), "\(corner)")
        let inside = pixel(image, inFrame: 48 + 50, 48 + 50)
        #expect(abs(Int(inside.green) - 199) <= 6 && Int(inside.red) < 90)
    }

    @Test("the handles of a selected annotation are not cut where the corner is round")
    func handlesAreNotCut() throws {
        let state = makeState()
        let view = makeView(state)
        // A dark color, so that the white of a handle shows against the margin.
        decorate(state, .solid(.charcoal), cornerRadius: 32)
        state.selectTool(.rectangle)
        state.pointerDown(at: CGPoint(x: 0, y: 0))
        state.pointerDragged(to: CGPoint(x: 100, y: 100), constrained: false)
        state.pointerUp(at: CGPoint(x: 100, y: 100), constrained: false)
        #expect(state.selectedAnnotation != nil)
        let image = try render(view)
        // The disc at the corner of the frame is 6 points out from the corner of the picture, in
        // the margin. This point is inside the bounding box of the picture and outside its round
        // corner: the margin is there, and the handle is white over it.
        let handle = pixel(image, inFrame: 48 - 6, 48 - 6)
        #expect(handle.red >= 240 && handle.green >= 240 && handle.blue >= 240, "\(handle)")
    }

    @Test("the shadow is under the picture, and the margin there is darker than far from it")
    func shadow() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white), margin: 80, shadow: 100)
        let image = try render(view)
        let under = pixel(image, inFrame: 80 + 400, 80 + 500 + 6)
        let above = pixel(image, inFrame: 80 + 400, 80 - 6)
        let far = pixel(image, inFrame: 2, 2)
        #expect(Int(under.red) < Int(far.red) - 20, "under \(under.red), far \(far.red)")
        #expect(Int(under.red) < Int(above.red) - 10, "under \(under.red), above \(above.red)")
        #expect(isNear(far, 255, 255, 255, within: 3))
    }

    @Test("with no shadow the margin is the color, all of it")
    func noShadow() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.white), margin: 80, shadow: 0)
        let image = try render(view)
        #expect(isNear(pixel(image, inFrame: 80 + 400, 80 + 500 + 6), 255, 255, 255, within: 1))
    }

    @Test("the wallpaper is drawn when it is there, the right way up, covering the frame")
    func wallpaper() throws {
        // 896 × 596 is the frame: the wallpaper is as large as it, in four colors.
        let quadrants = TestImages.drawn(width: 896, height: 596) { context in
            let colors: [(CGFloat, CGFloat, CGFloat)] = [
                (1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0),
            ]
            for (index, color) in colors.enumerated() {
                context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
                context.fill(
                    CGRect(
                        x: CGFloat(index % 2) * 448, y: CGFloat(index / 2) * 298, width: 448,
                        height: 298))
            }
        }
        let state = makeState(wallpaper: .ready(quadrants))
        let view = makeView(state)
        decorate(state, .wallpaper)
        let image = try render(view)
        #expect(isNear(pixel(image, inFrame: 10, 10), 255, 0, 0, within: 3))
        #expect(isNear(pixel(image, inFrame: 885, 10), 0, 255, 0, within: 3))
        #expect(isNear(pixel(image, inFrame: 10, 585), 0, 0, 255, within: 3))
        #expect(isNear(pixel(image, inFrame: 885, 585), 255, 255, 0, within: 3))
    }

    @Test("a wallpaper larger than the frame is cut at it, and the border is left empty")
    func wallpaperStaysInTheFrame() throws {
        // Twice as wide as the frame (896 × 596), so that covering the frame means drawing past
        // it, on both sides, into the border of the canvas.
        let wide = TestImages.flat(width: 1_792, height: 596, red: 0, green: 1, blue: 0)
        let state = makeState(wallpaper: .ready(wide))
        let view = makeView(state)
        decorate(state, .wallpaper)
        let image = try render(view)
        #expect(isNear(pixel(image, inFrame: 5, 100), 0, 255, 0, within: 3))
        #expect(isNear(pixel(image, inFrame: 890, 100), 0, 255, 0, within: 3))
        #expect(image.pixel(column: 5, row: 100).alpha == 0)
        #expect(image.pixel(column: Int(view.bounds.width) - 5, row: 100).alpha == 0)
        #expect(image.pixel(column: 100, row: 5).alpha == 0)
        #expect(image.pixel(column: 100, row: Int(view.bounds.height) - 5).alpha == 0)
    }

    @Test("with the wallpaper chosen and none to draw, the margin is the standard gradient")
    func wallpaperGone() throws {
        let state = makeState(wallpaper: .unavailable)
        let view = makeView(state)
        decorate(state, .wallpaper)
        let image = try render(view)
        let start = pixel(image, inFrame: 1, 1)
        #expect(abs(Int(start.red) - 91) <= 12 && abs(Int(start.blue) - 239) <= 12)
    }

    @Test("the wallpaper that arrives later is drawn the next time the canvas is")
    func wallpaperArrives() async throws {
        let red = TestImages.flat(width: 896, height: 596, red: 1, green: 0, blue: 0)
        let state = EditorState(
            imageSize: Self.imageSize, viewport: CGSize(width: 1_400, height: 1_000),
            wallpaperSource: { red })
        let view = makeView(state)
        decorate(state, .wallpaper)
        // The panel coming out is what asks for the wallpaper.
        state.setDecorationPanel(open: true)
        // On its way: the standard gradient is what is drawn.
        #expect(state.wallpaper == .fetching(previous: nil))
        let before = pixel(try render(view), inFrame: 10, 10)
        #expect(abs(Int(before.red) - 91) <= 16)
        for _ in 0..<10 { await Task.yield() }
        #expect(state.wallpaper == .ready(red))
        let after = pixel(try render(view), inFrame: 10, 10)
        #expect(isNear(after, 255, 0, 0, within: 3))
    }

    @Test("the crop tool shows nothing of the decoration: the picture and its border")
    func cropToolShowsThePicture() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.charcoal))
        state.selectTool(.crop)
        let image = try render(view)
        #expect(image.pixel(column: 5, row: 5).alpha == 0)
        let corner = image.pixel(column: Int(Self.padding) + 2, row: Int(Self.padding) + 2)
        #expect(corner.red >= 250 && corner.blue <= 3)
    }

    @Test("with the decoration off the canvas is what it was: no margin, nothing behind")
    func decorationOff() throws {
        let state = makeState()
        let view = makeView(state)
        decorate(state, .solid(.charcoal))
        state.setDecorated(false)
        let image = try render(view)
        #expect(image.pixel(column: 10, row: 10).alpha == 0)
        #expect(image.pixel(column: Int(Self.padding) + 2, row: Int(Self.padding) + 2).red >= 250)
    }

    // MARK: What is drawn is what is saved

    @Test("the frame on the canvas is the picture that Copy and Save make, pixel for pixel")
    func canvasIsTheExport() throws {
        let state = makeState()
        let view = makeView(state)
        state.setDecorated(true)
        state.setDecorationBackground(.gradient(.sunset))
        state.setDecorationMargin(60)
        state.setDecorationCornerRadius(20)
        state.setDecorationShadow(60)
        let shot = Shot(
            image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        let decoration = try #require(state.exportDecoration)
        let exported = try #require(
            Renderer.render(shot, annotations: [], decoration: decoration))
        #expect(Int(exported.image.width) == 920 && Int(exported.image.height) == 620)

        let canvas = try render(view)
        let saved = RenderedImage(exported.image)
        var different = 0
        for row in 0..<saved.height {
            for column in 0..<saved.width {
                let drawn = canvas.pixel(
                    column: column + Int(Self.padding), row: row + Int(Self.padding))
                let made = saved.pixel(column: column, row: row)
                if abs(Int(drawn.red) - Int(made.red)) > 6
                    || abs(Int(drawn.green) - Int(made.green)) > 6
                    || abs(Int(drawn.blue) - Int(made.blue)) > 6
                    || abs(Int(drawn.alpha) - Int(made.alpha)) > 6
                {
                    different += 1
                }
            }
        }
        // The corners are soft, and the two draw them a hair differently: a few of the pixels of
        // the four arcs, and none of the rest.
        #expect(different < 400, "\(different) of \(saved.width * saved.height) pixels differ")
    }

    @Test("with nothing behind, the squares are the screen's: the saved picture has none")
    func squaresAreNotSaved() throws {
        let state = makeState()
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        decorate(state, .transparent)
        let decoration = try #require(state.exportDecoration)
        let exported = try #require(
            Renderer.render(shot, annotations: [], decoration: decoration))
        let saved = RenderedImage(exported.image)
        #expect(saved.pixel(column: 2, row: 2).alpha == 0)
        #expect(saved.pixel(column: 10, row: 2).alpha == 0)
    }

    // MARK: The mouse and the redraw

    @Test("the dirty rectangle of a draft is where the frame puts it")
    func dirtyRectFollowsTheFrame() throws {
        let state = makeState()
        let view = makeView(state)
        let before = Annotation(
            id: 1, kind: .arrow, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 100, y: 100),
            style: AnnotationStyle())
        let after = Annotation(
            id: 1, kind: .arrow, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 200, y: 150),
            style: AnnotationStyle())
        let change = EditorState.DraftChange(before: before, after: after)
        let alone = try #require(view.draftDirtyRect(change))
        state.setDecorated(true)
        let framed = try #require(view.draftDirtyRect(change))
        #expect(framed == alone.offsetBy(dx: 48, dy: 48))
    }

    @Test("the mouse is at the points of the image, whatever the margin is")
    func mouseAtImagePoints() throws {
        let state = makeState()
        let view = makeView(state)
        let layer = try #require(view.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        state.setDecorated(true)
        state.selectTool(.rectangle)
        func event(_ type: NSEvent.EventType, atImage point: CGPoint) -> NSEvent {
            // The canvas has the border, and the frame is the picture and its margin.
            let onCanvas = CGPoint(x: point.x + 48 + Self.padding, y: point.y + 48 + Self.padding)
            return NSEvent.mouseEvent(
                with: type, location: view.convert(onCanvas, to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1)!
        }
        layer.mouseDown(with: event(.leftMouseDown, atImage: CGPoint(x: 100, y: 100)))
        layer.mouseDragged(with: event(.leftMouseDragged, atImage: CGPoint(x: 300, y: 200)))
        layer.mouseUp(with: event(.leftMouseUp, atImage: CGPoint(x: 300, y: 200)))
        let box = try #require(state.annotations.first).box
        #expect(abs(box.minX - 100) < 0.001 && abs(box.minY - 100) < 0.001)
        #expect(abs(box.maxX - 300) < 0.001 && abs(box.maxY - 200) < 0.001)
    }

    @Test("VoiceOver is told the size of what is saved, with the margin")
    func accessibility() {
        let state = makeState()
        let view = makeView(state)
        let alone = view.accessibilityLabel() ?? ""
        #expect(alone.contains("800") && alone.contains("500"))
        state.setDecorated(true)
        let framed = view.accessibilityLabel() ?? ""
        #expect(framed.contains("896") && framed.contains("596"))
        #expect(!framed.contains("800"))
    }
}
