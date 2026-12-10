import AppKit
import Combine

/// The canvas of the editor window (F-005): the screenshot with a border of 24 points, the
/// annotations on it, and the outline and the handles of the selected one.
///
/// It draws. The mouse is taken by the layer on top of it, `EditorCanvasEventView`, and the
/// zoom is the scroll view's: the canvas is as large as the image is at 100%, and the picture is
/// the same at every zoom. The annotations are drawn by the same function that draws the picture
/// that is copied or saved, so what is on the screen is what comes out.
///
/// While a text is typed it also holds the text view the words are typed in (`EditorTextView`,
/// ADR-021), above the layer of the mouse and over the box of the text. The view comes with the
/// typing and goes with it, and the canvas gives the keyboard to it and takes it back.
final class EditorCanvasView: NSView {
    /// The side of a handle on the screen, in points.
    private static let handleSide: CGFloat = 8

    private let shot: Shot
    private let state: EditorState
    /// The pictures of the mosaics, which are made when they are first drawn and kept after.
    private let mosaics: MosaicEffects
    private var changes: AnyCancellable?
    private var draftChanges: AnyCancellable?
    private var textEditingChanges: AnyCancellable?
    /// The view of the text that is being typed, if there is one.
    private var textView: EditorTextView?

    /// - Parameters:
    ///   - mosaics: Where the pictures of the mosaics are kept, for `shot`. The window makes its
    ///     own; a test puts in one that counts what it is asked to make.
    ///   - isCovered: Whether something over the canvas has the pointer at a point of the
    ///     window, so that the pointer there is the arrow and not the tool's (F-103: the capsule
    ///     of the automatic mosaic). By default nothing does.
    init(
        shot: Shot, state: EditorState, mosaics: MosaicEffects? = nil,
        isCovered: @escaping @MainActor (CGPoint) -> Bool = { _ in false }
    ) {
        self.shot = shot
        self.state = state
        self.mosaics = mosaics ?? MosaicEffects(shot: shot)
        let padding = EditorGeometry.canvasPadding
        super.init(
            frame: CGRect(
                x: 0, y: 0, width: state.imageSize.width + 2 * padding,
                height: state.imageSize.height + 2 * padding))

        let layer = EditorCanvasEventView(state: state, isCovered: isCovered)
        layer.frame = bounds
        layer.autoresizingMask = [.width, .height]
        addSubview(layer)

        // Something of the editor is about to change: a tool, an annotation, the selection, the
        // zoom. The picture follows it all.
        changes = state.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.needsDisplay = true }
        }
        // The draft changes with every move of the mouse, and only a part of the picture with it.
        draftChanges = state.draftChanges.sink { [weak self] change in
            MainActor.assumeIsolated { self?.draftChanged(change) }
        }
        // A text is begun, goes on, changes its look, or ends. One may be begun already: a
        // Preview starts the typing before it makes the canvas.
        textEditingChanges = state.textEditingChanges.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.textEditingChanged() }
        }
        textEditingChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The origin is at the top left, as for the points of the annotations.
    override var isFlipped: Bool { true }

    /// The border is left empty: the scroll view paints the color of the page behind the canvas,
    /// and behind the empty part of the window, so that the two are the same color by
    /// construction. That color is translucent, which a view that says it is opaque cannot paint.
    override var isOpaque: Bool { false }

    // MARK: The text that is being typed

    /// Puts the text view where the text is, as large as its box, and looking the way it does; or
    /// takes it away when the typing is over.
    private func textEditingChanged() {
        guard let editing = state.textEditing else {
            removeTextView()
            return
        }
        let annotation = editing.annotation
        let padding = EditorGeometry.canvasPadding
        let frame = annotation.box.offsetBy(dx: padding, dy: padding)

        if let textView {
            textView.apply(annotation.style)
            if textView.frame != frame { textView.frame = frame }
            return
        }
        let view = EditorTextView(text: annotation.text, style: annotation.style)
        view.frame = frame
        view.onTextChange = { [weak self] text in self?.state.textChanged(to: text) }
        view.onEscape = { [weak self] in self?.state.endTextEditing() }
        addSubview(view)
        textView = view
        // The caret goes after the words, and the keyboard to the text view. A canvas that is in
        // no window, as in a Preview, has no keyboard to give.
        view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
        window?.makeFirstResponder(view)
    }

    /// Takes the text view away. It is the first responder while the user types, and a view that
    /// is removed does not hand the keyboard back to anyone in particular, so the window gets it
    /// first.
    private func removeTextView() {
        guard let view = textView else { return }
        textView = nil
        if let window, window.firstResponder === view { window.makeFirstResponder(nil) }
        view.removeFromSuperview()
    }

    // MARK: Drawing

    /// How many points of the screen one point of the canvas is. In a scroll view that is its
    /// magnification, which is ahead of the state while a pinch is going on.
    private var magnification: CGFloat {
        enclosingScrollView?.magnification ?? state.zoom.scale
    }

    private func draftChanged(_ change: EditorState.DraftChange) {
        guard
            let rect = Self.dirtyRect(
                from: change.before, to: change.after, magnification: magnification)
        else { return }
        // A spotlight that begins or ends changes all of the picture, which comes as a rectangle
        // with no end: it is the canvas that is drawn again.
        setNeedsDisplay(rect.intersection(bounds))
    }

    /// The part of the canvas, in its own points, that is drawn again when the draft goes from
    /// `before` to `after`; nil when it is not a change. It is what differs between the two
    /// (`AnnotationRedraw`) with room round it: the edge of a line is soft, so it reaches a
    /// pixel or two beyond where it is, and a pixel is more than a point when zoomed out.
    static func dirtyRect(
        from before: Annotation?, to after: Annotation?, magnification: CGFloat
    ) -> CGRect? {
        let region = AnnotationRedraw.region(from: before, to: after)
        guard !region.isNull else { return nil }
        let room = 2 + 2 / max(magnification, 0.01)
        let padding = EditorGeometry.canvasPadding
        return region.insetBy(dx: -room, dy: -room).offsetBy(dx: padding, dy: padding)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let padding = EditorGeometry.canvasPadding
        let imageBounds = CGRect(origin: .zero, size: state.imageSize)

        context.saveGState()
        context.translateBy(x: padding, y: padding)
        drawScreenshot(in: context, bounds: imageBounds)
        // The same clip as the picture that is saved, which has nothing outside the image.
        context.clip(to: imageBounds)
        // The draft is on top of everything, so a mosaic that is being drawn hides all of it.
        let shown = state.draft.map { state.annotations + [$0] } ?? state.annotations
        // The pictures of mosaics that are gone, or never came to be, are let go, and so are the
        // pictures of the regions' effects that no region has any more.
        mosaics.keep(only: Set(shown.map(\.id)))
        mosaics.keepBases(for: shown)
        Renderer.draw(shown, in: context, mosaics: mosaics)
        drawAutoMarks(of: shown, in: context)
        context.restoreGState()

        if let selected = state.selectedAnnotation {
            context.saveGState()
            context.translateBy(x: padding, y: padding)
            drawSelection(of: selected, in: context)
            context.restoreGState()
        }
    }

    /// The screenshot, upright: the context is flipped, and an image is drawn the other way up.
    private func drawScreenshot(in context: CGContext, bounds: CGRect) {
        context.saveGState()
        context.interpolationQuality = .high
        context.translateBy(x: bounds.minX, y: bounds.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(shot.image, in: CGRect(origin: .zero, size: bounds.size))
        context.restoreGState()
    }

    /// A thin dashed line round each region that the automatic mosaic put on and the user has not
    /// touched since (F-103): it shows where detection found something. A dark dashed line over
    /// a light one, so that it shows on any picture. It is as thin on the screen at every zoom,
    /// and it is only on the screen: the picture that is saved has none, and neither has a
    /// region that the user has changed.
    private func drawAutoMarks(of annotations: [Annotation], in context: CGContext) {
        let regions = annotations.filter { $0.kind == .region && $0.isAuto }
        guard !regions.isEmpty else { return }
        let unit = 1 / magnification
        context.saveGState()
        for region in regions {
            context.setLineDash(phase: 0, lengths: [])
            context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
            context.setLineWidth(1.5 * unit)
            context.stroke(region.box)
            context.setLineDash(phase: 0, lengths: [3 * unit, 3 * unit])
            context.setStrokeColor(CGColor(gray: 0, alpha: 0.75))
            context.setLineWidth(unit)
            context.stroke(region.box)
        }
        context.restoreGState()
    }

    /// A light line round the annotation, and its handles. They are as large on the screen at
    /// every zoom, so what is drawn is in units of `1 / magnification`.
    private func drawSelection(of annotation: Annotation, in context: CGContext) {
        let unit = 1 / magnification
        let accent = NSColor.controlAccentColor.cgColor
        let white = CGColor(gray: 1, alpha: 1)

        // A white line under the colored one, so that the outline shows on any screenshot.
        let outline = annotation.paintedBounds.insetBy(dx: -3 * unit, dy: -3 * unit)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.8))
        context.setLineWidth(3 * unit)
        context.stroke(outline)
        context.setStrokeColor(accent)
        context.setLineWidth(unit)
        context.stroke(outline)

        let side = Self.handleSide * unit
        context.setFillColor(white)
        context.setStrokeColor(accent)
        context.setLineWidth(1.5 * unit)
        for (_, position) in annotation.handlePositions {
            let square = CGRect(
                x: position.x - side / 2, y: position.y - side / 2, width: side, height: side)
            context.fill(square)
            context.stroke(square)
        }
    }

    // MARK: Accessibility

    /// The picture is one thing for VoiceOver, except while a text is typed: its text view is
    /// then one, and has to be reached.
    override func isAccessibilityElement() -> Bool { textView == nil }

    override func accessibilityRole() -> NSAccessibility.Role? { .image }

    override func accessibilityLabel() -> String? {
        EditorText.canvasAccessibilityLabel(
            pixelWidth: shot.image.width, pixelHeight: shot.image.height,
            annotationCount: state.annotations.count)
    }
}
