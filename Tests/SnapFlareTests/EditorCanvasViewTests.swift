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

    private func makeView(
        _ state: EditorState, scale: CGFloat = 1
    ) -> EditorCanvasView {
        let shot = Shot(
            image: TestImages.redBlue(
                width: Int(Self.imageSize.width * scale), height: Int(Self.imageSize.height * scale)
            ),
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

    // MARK: The selection

    @Test(
        "the selected annotation has a white handle on each corner and in the middle of each edge")
    func handles() throws {
        let state = makeState()
        draw(state, .rectangle, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
        #expect(state.selection != nil)

        let image = try render(makeView(state))
        for (x, y) in [
            (100, 100), (300, 100), (300, 200), (100, 200), (200, 100), (300, 150), (200, 200),
            (100, 150),
        ] {
            #expect(pixel(image, CGFloat(x), CGFloat(y)).isWhite, "(\(x), \(y))")
        }
        // The inside is the image.
        #expect(isRed(pixel(image, 150, 150)))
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

    @Test("an arrow has two handles, at its two ends")
    func arrowHandles() throws {
        let state = makeState()
        draw(state, .arrow, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 100))

        let image = try render(makeView(state))
        #expect(pixel(image, 100, 100).isWhite)
        #expect(pixel(image, 300, 100).isWhite)
        #expect(!pixel(image, 200, 100).isWhite)
    }

    @Test("a handle is as large on the screen at every zoom: 8 points, so fewer when zoomed in")
    func handleSizeIsOnTheScreen() throws {
        func whiteRun(zoom: CGFloat) throws -> Int {
            let state = makeState()
            draw(state, .rectangle, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200))
            state.userZoomed(to: zoom)
            let image = try render(makeView(state))
            let row = Int(Self.padding) + 100
            return image.runs(inRow: row) { $0.isWhite }.map(\.count).max() ?? 0
        }

        let atOne = try whiteRun(zoom: 1)
        let atTwo = try whiteRun(zoom: 2)
        let atHalf = try whiteRun(zoom: 0.5)
        // Inside the 8-point square there is a border of 1.5 points: 6.5 points of white at 100%
        // (the edge of it is not quite white).
        #expect((5...7).contains(atOne), "\(atOne)")
        // The canvas has half as many points in the same square at 200%, and twice as many at 50%.
        #expect(abs(atTwo * 2 - atOne) <= 2, "\(atTwo)")
        #expect(abs(atHalf - atOne * 2) <= 3, "\(atHalf)")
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
