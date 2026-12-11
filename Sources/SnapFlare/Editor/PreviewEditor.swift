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
    static func state(
        imageSize: CGSize = CGSize(width: 800, height: 500),
        viewport: CGSize = CGSize(width: 900, height: 620), strokes: [Stroke] = [],
        undone: Int = 0, autoRegions: [CGRect] = [], crop: CGRect? = nil,
        tool: EditorTool = .arrow, select: CGPoint? = nil, dragging: Stroke? = nil,
        choosing: CGRect? = nil
    ) -> EditorState {
        let state = EditorState(imageSize: imageSize, viewport: viewport)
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
        return state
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
