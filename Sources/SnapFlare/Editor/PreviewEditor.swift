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

    /// Three step markers on an image of 800 × 500 points (M12.3): a plain one, one with an
    /// arrow, and a larger one of another colour with an arrow. They count 1, 2, 3.
    static let steps: [Stroke] = [
        Stroke(
            tool: .step, from: CGPoint(x: 150, y: 160), to: CGPoint(x: 150, y: 160),
            style: AnnotationStyle(color: .red, width: .medium)),
        Stroke(
            tool: .step, from: CGPoint(x: 320, y: 230), to: CGPoint(x: 450, y: 180),
            style: AnnotationStyle(color: .red, width: .medium)),
        Stroke(
            tool: .step, from: CGPoint(x: 540, y: 330), to: CGPoint(x: 670, y: 280),
            style: AnnotationStyle(color: .blue, stepSize: .large)),
    ]

    /// A step marker whose arrow is bent (M12.3): the bend handle is pulled up after the marker is
    /// made, as the user does it. The marker stays selected, so its chrome shows.
    static func bentStep() -> EditorState {
        let state = state(
            strokes: [
                Stroke(
                    tool: .step, from: CGPoint(x: 220, y: 280), to: CGPoint(x: 520, y: 280),
                    style: AnnotationStyle(color: .red, width: .medium))
            ])
        state.pointerDown(at: CGPoint(x: 370, y: 280))
        state.pointerDragged(to: CGPoint(x: 370, y: 170), constrained: false)
        state.pointerUp(at: CGPoint(x: 370, y: 170), constrained: false)
        return state
    }

    /// Five lines of a page, as the regions that detection could find in them, on an image of
    /// 800 × 500 points.
    static let sampleRegions: [CGRect] = (0..<5).map {
        CGRect(x: 120, y: 60 + 70 * CGFloat($0), width: 240, height: 22)
    }

    /// A link and a text as QR codes on an image of 800 × 500 points, for the previews of the
    /// bars, where what counts is that there are codes.
    static let sampleQRCodes: [QRCode] = [
        QRCode(
            payload: QRPayload(decoded: "https://example.com/hello"),
            rect: CGRect(x: 120, y: 80, width: 110, height: 110)),
        QRCode(
            payload: QRPayload(decoded: "Hello, SnapFlare!"),
            rect: CGRect(x: 420, y: 260, width: 110, height: 110)),
    ]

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
        if detecting { auto.start() }
        return auto
    }

    /// The QR codes of a picture, for a preview of their button, their badges or their cards: a
    /// search that is over and found `codes`, which are shown when `isOn`; or, with `searching`,
    /// one that never ends, as the one that has just begun.
    static func qr(_ codes: [QRCode] = [], isOn: Bool = false, searching: Bool = false)
        -> QRCodeScan
    {
        guard searching else { return QRCodeScan(found: codes, isOn: isOn) }
        let scan = QRCodeScan(detect: {
            try? await Task.sleep(for: .seconds(3600))
            return []
        })
        scan.start()
        return scan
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
    ///   - choosing: A drag from the top left to the bottom right in original image points.
    ///     Start outside a restored crop to make a new choice rather than moving it.
    ///   - hovering: A point that the mouse is on, once the rest is done: a handle that it is on
    ///     is larger, and a mark of the crop is thicker (M10.7).
    ///   - pressing: A point that the mouse is pressed on and not let go of: a handle that it
    ///     presses is filled with the accent color, and what it takes hold of is being changed.
    ///   - pixelScale: Pixels to a point of the screenshot: 2 for a Retina one.
    ///   - decoration: The style of the decoration, which is the standard one when nil.
    ///   - decorated: Whether the decoration is on, as the switch of its panel says.
    ///   - panel: Whether the panel of the decoration is out, as a click on its handle leaves it.
    ///   - wallpaper: What the window knows of the wallpaper, as the panel shows it. The panel
    ///     does not ask for it again here, since there is no screen to ask.
    ///   - customImage: The picture of the user's own that the window has, as the panel and the
    ///     decoration show it: `ownPicture()` is a made-up one.
    ///   - customImageStatus: What became of the file that was chosen last, as the panel shows
    ///     it: being read, or not a picture.
    static func state(
        imageSize: CGSize = CGSize(width: 800, height: 500),
        viewport: CGSize = CGSize(width: 900, height: 620), strokes: [Stroke] = [],
        undone: Int = 0, autoRegions: [CGRect] = [], crop: CGRect? = nil,
        tool: EditorTool = .arrow, select: CGPoint? = nil, dragging: Stroke? = nil,
        choosing: CGRect? = nil, hovering: CGPoint? = nil, pressing: CGPoint? = nil,
        pixelScale: CGFloat = 1, decoration: DecorationStyle? = nil,
        decorated: Bool = false, panel: Bool = false, wallpaper: WallpaperState = .notAsked,
        customImage: CGImage? = nil, customImageStatus: CustomImageStatus = .idle
    ) -> EditorState {
        let state = EditorState(
            imageSize: imageSize, viewport: viewport, pixelScale: pixelScale,
            wallpaper: wallpaper, customImage: customImage, customImageStatus: customImageStatus)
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
        if let pressing {
            state.pointerDown(at: pressing)
        } else if let hovering {
            state.pointerMoved(to: hovering)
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

    /// A made-up picture of the user's own, `width` × `height` pixels: a dusk from violet to amber
    /// across the picture, with a few soft discs. Nobody's picture, and not the wallpaper above,
    /// so that the two can be told apart; the previews and the tests that need one use it.
    static func ownPicture(width: Int = 1600, height: Int = 1000) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let w = CGFloat(width)
        let h = CGFloat(height)
        let dusk = CGGradient(
            colorsSpace: space,
            colors: [
                CGColor(red: 0.30, green: 0.14, blue: 0.62, alpha: 1),
                CGColor(red: 0.98, green: 0.70, blue: 0.22, alpha: 1),
            ] as CFArray,
            locations: [0, 1])!
        context.drawLinearGradient(
            dusk, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
        let discs: [(x: CGFloat, y: CGFloat, size: CGFloat, alpha: CGFloat)] = [
            (0.22, 0.62, 0.34, 0.22), (0.58, 0.30, 0.46, 0.18), (0.82, 0.70, 0.24, 0.26),
        ]
        for disc in discs {
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: disc.alpha))
            let side = min(w, h) * disc.size
            context.fillEllipse(
                in: CGRect(
                    x: w * disc.x - side / 2, y: h * disc.y - side / 2, width: side, height: side))
        }
        return context.makeImage()!
    }

    /// A made-up picture of the user's own that is see-through in places, as a PNG with no
    /// background is, `width` × `height` pixels: a solid violet disc, a half-clear amber ring
    /// round it, and nothing at all outside the ring. Nobody's picture; the previews and a test
    /// that need one use it.
    static func seeThroughPicture(width: Int = 1200, height: Int = 800) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // A context made with no data starts clear, which is what is wanted outside the ring.
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let middle = CGPoint(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        let side = CGFloat(min(width, height))
        func disc(_ size: CGFloat) -> CGRect {
            CGRect(
                x: middle.x - side * size / 2, y: middle.y - side * size / 2,
                width: side * size, height: side * size)
        }
        context.setFillColor(CGColor(red: 0.98, green: 0.70, blue: 0.22, alpha: 0.5))
        context.fillEllipse(in: disc(0.92))
        context.setFillColor(CGColor(red: 0.30, green: 0.14, blue: 0.62, alpha: 1))
        context.fillEllipse(in: disc(0.6))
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
        state.setStepSize(stroke.style.stepSize)
        state.setTextSize(stroke.style.textSize)
        state.setFilled(stroke.style.isFilled)
        state.setTextBackground(stroke.style.textBackground)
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
