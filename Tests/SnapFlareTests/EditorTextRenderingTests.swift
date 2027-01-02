import AppKit
import Testing

@testable import SnapFlare

/// What the user sees while a text is typed, against what the saved picture has of it (F-005,
/// M3.2b): the canvas with its text view, drawn into a bitmap with no window or screen, and the
/// picture that `Renderer` makes of the same annotation, compared pixel by pixel round the box.
/// What a real screen and a real window do with the view is for the L4 steps of F-005.
@MainActor
@Suite("EditorTextRendering")
struct EditorTextRenderingTests {
    private static let padding = EditorGeometry.canvasPadding
    private static let imageSize = CGSize(width: 260, height: 160)

    /// One text, in the style it is typed in.
    struct Sample: Sendable, CustomTestStringConvertible {
        let words: String
        var size: TextSize = .pt24
        var color: AnnotationColor = .green
        var background = false

        var testDescription: String {
            "\(words.debugDescription) \(size) \(color)\(background ? " on a background" : "")"
        }
    }

    private func shot(scale: CGFloat) -> Shot {
        Shot(
            image: TestImages.redBlue(
                width: Int(Self.imageSize.width * scale),
                height: Int(Self.imageSize.height * scale)), scale: scale)
    }

    /// The state of the editor with `sample` typed at (20, 14), the way the text view reports it.
    private func typing(_ sample: Sample) -> EditorState {
        let state = EditorState(
            imageSize: Self.imageSize, viewport: CGSize(width: 900, height: 600))
        state.selectTool(.text)
        state.setColor(sample.color)
        state.setTextSize(sample.size)
        state.setTextBackground(sample.background ? .solid : .none)
        state.pointerDown(at: CGPoint(x: 20, y: 14))
        state.textChanged(to: sample.words)
        return state
    }

    /// The canvas as it shows the typing, `scale` pixels to a point, with the border cut off: the
    /// same size as the picture that is saved.
    private func onScreen(_ state: EditorState, scale: CGFloat) throws -> RenderedImage {
        let view = EditorCanvasView(shot: shot(scale: scale), state: state)
        view.appearance = NSAppearance(named: .aqua)
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * scale),
                pixelsHigh: Int(view.bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0))
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        let border = Self.padding * scale
        let picture = try #require(
            rep.cgImage?.cropping(
                to: CGRect(
                    x: border, y: border, width: Self.imageSize.width * scale,
                    height: Self.imageSize.height * scale)))
        return RenderedImage(picture)
    }

    /// The picture that is saved, with the same text kept.
    private func saved(_ annotation: Annotation, scale: CGFloat) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot(scale: scale), annotations: [annotation]))
        return RenderedImage(result.image)
    }

    /// The frame of a box, which is in points with the origin at the top left, in the geometry of
    /// `RenderedImage.differences`: pixels, with the origin at the bottom left.
    private func frame(of box: CGRect, in image: RenderedImage, scale: CGFloat) -> CGRect {
        let outset: CGFloat = 3
        return CGRect(
            x: box.minX * scale - outset, y: CGFloat(image.height) - box.maxY * scale - outset,
            width: box.width * scale + 2 * outset, height: box.height * scale + 2 * outset)
    }

    private func differences(_ sample: Sample, scale: CGFloat) throws -> (count: Int, pixels: Int) {
        let state = typing(sample)
        let annotation = try #require(state.textEditing?.annotation)
        let screen = try onScreen(state, scale: scale)
        let picture = try saved(annotation, scale: scale)
        #expect(screen.width == picture.width && screen.height == picture.height)

        let frame = frame(of: annotation.box, in: picture, scale: scale)
        // The comparison would hold for two blank pictures: the text is on the screen.
        let plain = try #require(Renderer.render(shot(scale: scale), annotations: []))
        #expect(
            screen.differences(from: RenderedImage(plain.image), in: frame) > 0,
            "nothing of the text is on the screen")
        let pixels = Int(frame.width * frame.height)
        return (picture.differences(from: screen, in: frame), pixels)
    }

    // The words in every size, with and without a background, in one line and in several, with
    // a break at the end and a gap in the middle, in Latin letters and in Chinese.
    nonisolated static let samples: [Sample] = [
        Sample(words: "Hello"),
        Sample(words: "Hello", size: .pt12),
        Sample(words: "Hello", size: .pt16),
        Sample(words: "Hello", size: .pt36),
        Sample(words: "Hi", size: .pt48),
        Sample(words: "Hi", size: .pt96, color: .red),
        Sample(words: "Two\nlines\n\nand a gap"),
        Sample(words: "Ends with a break\n"),
        Sample(words: "Hello", color: .blue, background: true),
        Sample(words: "Hello", size: .pt36, color: .yellow, background: true),
        Sample(words: "Hi", size: .pt96, color: .purple, background: true),
        Sample(words: "Two\nlines", size: .pt16, color: .purple, background: true),
        Sample(words: "纯中文的一行字"),
        Sample(words: "纯中文的一行字", size: .pt16),
        Sample(words: "纯中文的一行字", size: .pt36),
        Sample(words: "中文", size: .pt72, background: true),
        Sample(words: "中英 mixed 文", background: true),
        Sample(words: "两行\n中文"),
    ]

    /// The two are drawn by the same TextKit stack, so in a bitmap with no window and no screen
    /// they are the same down to the last bit, also for a line of Chinese at one pixel to a
    /// point. A real screen may be a pixel off for such a line (F-005), and that is for L4.
    @Test(
        "the words on the screen are the words in the saved picture, pixel for pixel",
        arguments: samples, [1, 2] as [CGFloat])
    func same(sample: Sample, scale: CGFloat) throws {
        let result = try differences(sample, scale: scale)
        #expect(result.count == 0, "\(result.count) of \(result.pixels) pixels differ")
    }

    @Test("the check sees a difference when there is one: a text that is not the same is found")
    func differentWordsDiffer() throws {
        let state = typing(Sample(words: "Hello"))
        let annotation = try #require(state.textEditing?.annotation)
        let other = TextLayout.annotation(
            "Hellp", at: annotation.start, style: annotation.style, id: annotation.id)
        let screen = try onScreen(state, scale: 2)
        let picture = try saved(other, scale: 2)

        let frame = frame(of: annotation.box, in: picture, scale: 2)
        #expect(picture.differences(from: screen, in: frame) > 0)
    }
}
