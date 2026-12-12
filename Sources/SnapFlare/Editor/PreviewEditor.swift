import CoreGraphics

/// Synthetic editor states for the previews. Nothing here comes from the screen or the disk.
///
/// The annotations are made the way the user makes them, with the tools and the mouse of
/// `EditorState`, so a preview shows what the real thing would.
@MainActor
enum PreviewEditor {
    /// One drag with a tool. A pen or a mosaic goes through the points of `through` on its way
    /// from `from` to `to`; the other tools ignore them. A text is a press at `from` and the words
    /// of `text`; the other tools ignore those.
    struct Stroke {
        let tool: EditorTool
        let from: CGPoint
        let to: CGPoint
        var through: [CGPoint] = []
        var style = AnnotationStyle()
        var text = ""
    }

    /// A text saying `text`, with its top left corner at `point`.
    static func words(
        _ text: String, at point: CGPoint, style: AnnotationStyle = AnnotationStyle()
    ) -> Stroke {
        Stroke(tool: .text, from: point, to: point, style: style, text: text)
    }

    /// An arrow, a rectangle and an ellipse on an image of 800 × 500 points.
    static let sample: [Stroke] = [
        Stroke(
            tool: .arrow, from: CGPoint(x: 120, y: 400), to: CGPoint(x: 340, y: 270),
            style: AnnotationStyle(color: .red, width: .medium)),
        Stroke(
            tool: .rectangle, from: CGPoint(x: 400, y: 80), to: CGPoint(x: 640, y: 210),
            style: AnnotationStyle(color: .blue, width: .thick)),
        Stroke(
            tool: .ellipse, from: CGPoint(x: 470, y: 290), to: CGPoint(x: 690, y: 430),
            style: AnnotationStyle(color: .green, width: .medium, isFilled: true)),
    ]

    /// Five lines of a page, as the regions that detection could find in them, on an image of
    /// 800 × 500 points.
    static let sampleRegions: [CGRect] = (0..<5).map {
        CGRect(x: 120, y: 60 + 70 * CGFloat($0), width: 240, height: 22)
    }

    /// The automatic mosaic of a state, for a preview of its button, its veil or its note. The
    /// detector never answers, so that the detection of one that `detecting` has begun goes on for
    /// as long as the preview is looked at; unless `finding` says what it finds, rects of the
    /// picture, which it answers with at once. The regions on the picture are the state's, with
    /// `state(autoRegions:)`.
    static func auto(
        for state: EditorState, detecting: Bool = false, finding: [CGRect]? = nil
    ) -> AutoMosaic {
        let auto = AutoMosaic(
            state: state,
            detect: {
                if let finding {
                    return finding.map { SensitiveRegion(rect: $0, categories: [.phoneNumber]) }
                }
                try await Task.sleep(for: .seconds(3600))
                return []
            })
        if detecting { auto.buttonTapped() }
        return auto
    }

    /// A state with `strokes` drawn, then `undone` of them undone.
    ///
    /// - Parameters:
    ///   - tool: The tool at the end. The last annotation drawn stays selected only when this is
    ///     the tool that drew it, as when the user keeps drawing, and it is a shape or a text: a
    ///     pen or a mosaic is never left selected.
    ///   - select: A point to click with the select tool, to select what is there. The tool is
    ///     then the select tool, whatever `tool` says.
    ///   - dragging: A drag that has begun and not ended, as the canvas shows it while the mouse
    ///     is down; for a text, the text with its words typed and not ended.
    ///   - autoRegions: Regions that the automatic mosaic put on, after the strokes and what was
    ///     undone: nobody has touched them.
    ///   - crop: A cut that was made after all of that, as the ✓ of the crop tool makes it: the
    ///     picture is then this part of the image, in image points. The annotations are as they
    ///     were drawn.
    ///   - choosing: A selection of the crop tool, made and let go of, in the picture as it is
    ///     after `crop`: the buttons of the crop are under it. The tool is then the crop tool,
    ///     whatever `tool` says.
    ///   - pixelScale: Pixels to a point of the screenshot: 2 for a Retina one.
    ///   - decoration: The style of the decoration, which is the standard one when nil.
    ///   - decorated: Whether the decoration is on, as the switch of its panel says.
    ///   - panel: Whether the panel of the decoration is out, as a click on its handle leaves it.
    ///   - wallpaper: What the window knows of the wallpaper, as the panel shows it. The panel
    ///     does not ask for it again here, since there is no screen to ask.
    static func state(
        imageSize: CGSize = CGSize(width: 800, height: 500),
        viewport: CGSize = CGSize(width: 900, height: 620), strokes: [Stroke] = [],
        undone: Int = 0, autoRegions: [CGRect] = [], crop: CGRect? = nil,
        tool: EditorTool = .arrow, select: CGPoint? = nil, dragging: Stroke? = nil,
        choosing: CGRect? = nil, pixelScale: CGFloat = 1, decoration: DecorationStyle? = nil,
        decorated: Bool = false, panel: Bool = false, wallpaper: WallpaperState = .notAsked
    ) -> EditorState {
        let state = EditorState(
            imageSize: imageSize, viewport: viewport, pixelScale: pixelScale,
            wallpaper: wallpaper)
        for stroke in strokes {
            begin(stroke, on: state)
            state.pointerUp(at: stroke.to, constrained: false)
        }
        for _ in 0..<undone { state.undo() }
        state.addAutoRegions(autoRegions)
        if let crop { state.crop(to: crop) }
        if let choosing {
            let corner = CGPoint(x: choosing.maxX, y: choosing.maxY)
            state.selectTool(.crop)
            state.pointerDown(at: choosing.origin)
            state.pointerDragged(to: corner, constrained: false)
            state.pointerUp(at: corner, constrained: false)
        } else if let select {
            state.selectTool(.select)
            state.pointerDown(at: select)
            state.pointerUp(at: select, constrained: false)
        } else if let dragging {
            begin(dragging, on: state)
        } else {
            state.selectTool(tool)
        }
        if let decoration {
            // A color of the user's own is remembered by choosing it, and then the background is
            // what the style says.
            if let color = decoration.customColor { state.setDecorationBackground(.custom(color)) }
            state.setDecorationBackground(decoration.background)
            state.setDecorationMargin(decoration.margin)
            state.setDecorationCornerRadius(decoration.cornerRadius)
            state.setDecorationShadow(decoration.shadow)
        }
        if decorated { state.setDecorated(true) }
        if panel { state.setDecorationPanel(open: true) }
        return state
    }

    /// A made-up wallpaper of `width` × `height` pixels: a sky from teal to coral, a sun, and two
    /// hills. It is nobody's wallpaper, and the previews and the tests that need one use it.
    static func wallpaper(width: Int = 1512, height: Int = 982) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let w = CGFloat(width)
        let h = CGFloat(height)
        let sky = CGGradient(
            colorsSpace: space,
            colors: [
                CGColor(red: 0.98, green: 0.55, blue: 0.45, alpha: 1),
                CGColor(red: 0.13, green: 0.55, blue: 0.62, alpha: 1),
            ] as CFArray,
            locations: [0, 1])!
        context.drawLinearGradient(
            sky, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h), options: [])
        context.setFillColor(CGColor(red: 1, green: 0.92, blue: 0.7, alpha: 1))
        context.fillEllipse(
            in: CGRect(x: w * 0.62, y: h * 0.45, width: h * 0.22, height: h * 0.22))
        context.setFillColor(CGColor(red: 0.12, green: 0.25, blue: 0.3, alpha: 1))
        context.fillEllipse(
            in: CGRect(x: -w * 0.2, y: -h * 0.55, width: w * 0.9, height: h * 0.85))
        context.setFillColor(CGColor(red: 0.07, green: 0.16, blue: 0.2, alpha: 1))
        context.fillEllipse(
            in: CGRect(x: w * 0.3, y: -h * 0.6, width: w * 0.95, height: h * 0.8))
        return context.makeImage()!
    }

    /// Presses the mouse where `stroke` starts and drags it to where it ends, without letting go.
    private static func begin(_ stroke: Stroke, on state: EditorState) {
        // The select tool first, so that nothing is selected and the style below is that of the
        // tool and not of the annotation drawn before.
        state.selectTool(.select)
        state.selectTool(stroke.tool)
        state.setColor(stroke.style.color)
        state.setWidth(stroke.style.width)
        state.setTextSize(stroke.style.textSize)
        state.setFilled(stroke.style.isFilled)
        state.setEffect(stroke.style.effect)
        state.setStrength(stroke.style.strength)
        state.setDim(stroke.style.dim)
        state.pointerDown(at: stroke.from)
        if stroke.tool == .text {
            state.textChanged(to: stroke.text)
            return
        }
        for point in stroke.through {
            state.pointerDragged(to: point, constrained: false)
        }
        state.pointerDragged(to: stroke.to, constrained: false)
    }
}
