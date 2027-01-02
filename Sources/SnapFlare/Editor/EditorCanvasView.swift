import AppKit
import Combine

/// The canvas of the editor window (F-005): the picture with a border of 24 points, the
/// annotations on it, and the frame and the handles of the selected one (M10.7). The picture is the
/// whole screenshot, or the part of it that is kept (M10.2); what is outside it is not drawn, and
/// the annotations are where they are on the screenshot.
///
/// It draws. The mouse is taken by the layer on top of it, `EditorCanvasEventView`, and the
/// zoom is the scroll view's: the canvas is as large as the picture is at 100%, and the picture
/// is the same at every zoom. The annotations are drawn by the same function that draws the
/// picture that is copied or saved, so what is on the screen is what comes out.
///
/// While a text is typed it also holds the text view the words are typed in (`EditorTextView`,
/// ADR-021), above the layer of the mouse and over the box of the text. The view comes with the
/// typing and goes with it, and the canvas gives the keyboard to it and takes it back.
final class EditorCanvasView: NSView {
    private let shot: Shot
    private let state: EditorState
    /// Whether the selected annotation is drawn with its frame and handles. The editing of a
    /// selection draws them itself, over the picture and not only inside it (F-014).
    private let drawsSelection: Bool
    /// Quick edit supplies its selection. The editor previews the watermark inside the
    /// pending crop, or on the committed picture when there is no pending crop.
    var watermarkPicture: CGRect?
    /// The look of the selection, asked for each time it is drawn, so that a change in the
    /// settings of the system, such as Increase Contrast, is seen at once. A test or a preview
    /// puts in its own.
    var chromeStyle: @MainActor () -> ChromePainter.Style = { ChromePainter.Style.system }
    /// The pictures of the mosaics, which are made when they are first drawn and kept after.
    private let mosaics: MosaicEffects
    /// The shadow of the decoration, and the wallpaper when it is blurred, which are made when
    /// they are first drawn and kept until what they are made from changes.
    private let decorationCache = DecorationCache()
    private var changes: AnyCancellable?
    private var draftChanges: AnyCancellable?
    private var textEditingChanges: AnyCancellable?
    private var pictureChanges: AnyCancellable?
    private var cropSelectionChanges: AnyCancellable?
    private var activeHandleChanges: AnyCancellable?
    /// The view of the text that is being typed, if there is one.
    private var textView: EditorTextView?

    /// - Parameters:
    ///   - mosaics: Where the pictures of the mosaics are kept, for `shot`. The window makes its
    ///     own; a test puts in one that counts what it is asked to make.
    ///   - isCovered: Whether something over the canvas has the pointer at a point of the
    ///     window, so that the pointer there is the arrow and not the tool's (F-103: the capsule
    ///     of the automatic mosaic). By default nothing does.
    ///   - handlesPointer: Whether the canvas takes the mouse itself, with the layer on top of
    ///     it. A canvas that something else takes the mouse for, as the editing of a selection
    ///     does (F-014), only draws, and holds the text view.
    ///   - drawsSelection: Whether it draws the frame and the handles of the selected
    ///     annotation. The editing of a selection says no, and draws them in a layer of its own,
    ///     which the region does not cut.
    init(
        shot: Shot, state: EditorState, mosaics: MosaicEffects? = nil,
        isCovered: @escaping @MainActor (CGPoint) -> Bool = { _ in false },
        handlesPointer: Bool = true, drawsSelection: Bool = true
    ) {
        self.shot = shot
        self.state = state
        self.drawsSelection = drawsSelection
        self.mosaics = mosaics ?? MosaicEffects(shot: shot)
        super.init(
            frame: CGRect(
                origin: .zero, size: EditorCanvasGeometry.canvasSize(forPicture: state.frame)))

        wantsLayer = true
        layer?.addSublayer(cropFlow.layer)
        if handlesPointer {
            let layer = EditorCanvasEventView(state: state, isCovered: isCovered)
            layer.frame = bounds
            layer.autoresizingMask = [.width, .height]
            addSubview(layer)
        }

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
        // The picture is cut, or the cut is taken back: the canvas is as large as the new picture.
        pictureChanges = state.pictureChanges.sink { [weak self] change in
            MainActor.assumeIsolated { self?.pictureChanged(change) }
        }
        // What the crop tool has chosen changes with every move of the mouse, and so does the
        // part of the picture that is drawn again.
        cropSelectionChanges = state.cropSelectionChanges.sink { [weak self] change in
            MainActor.assumeIsolated { self?.cropSelectionChanged(change) }
        }
        // The mouse comes to a handle or leaves it, or presses it: it is drawn larger, or filled.
        activeHandleChanges = state.activeHandleChanges.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.activeHandleChanged() }
        }
        textEditingChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The blue flow on the crop selection (F-024), constant in screen points at any zoom.
    private let cropFlow = SelectionFlowDriver()

    /// The origin is at the top left, as for the points of the annotations.
    override var isFlipped: Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { cropFlow.disappear() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncCropFlowBacking()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncCropFlowBacking()
    }

    /// Sublayers do not inherit the backing scale; match it so the flow is crisp on Retina.
    private func syncCropFlowBacking() {
        cropFlow.setBackingScale(
            window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
    }

    /// The crop selection in the canvas's own coordinates, where the flow layer sits. The crop
    /// itself is drawn in picture coordinates inside a context translated by the canvas offset,
    /// so the flow must use the same offset (F-024); nil choices give a zero rect.
    static func cropFlowRect(for chosen: CGRect?, picture: CGRect) -> CGRect {
        chosen.map { EditorCanvasGeometry.canvasRect(forImageRect: $0, picture: picture) } ?? .zero
    }

    /// Maps the crop tool's state onto the flow (F-024): it plays while the crop selection is
    /// visible, constant in screen points by dividing by the magnification.
    private func updateCropFlow() {
        guard window != nil else {
            cropFlow.disappear()
            return
        }
        cropFlow.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let chosen = state.tool == .crop ? state.cropSelection : nil
        cropFlow.update(
            rect: Self.cropFlowRect(for: chosen, picture: state.frame), visible: chosen != nil,
            scale: magnification)
    }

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
        let frame = EditorCanvasGeometry.canvasRect(
            forImageRect: annotation.box, picture: state.frame)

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
        guard let rect = draftDirtyRect(change) else { return }
        // A spotlight that begins or ends changes all of the picture, which comes as a rectangle
        // with no end: it is the canvas that is drawn again.
        setNeedsDisplay(rect.intersection(bounds))
    }

    /// The part of the canvas that is drawn again when the draft changes. `dirtyRect` has it for
    /// a canvas whose frame is the whole screenshot; it is moved to where the frame is.
    func draftDirtyRect(_ change: EditorState.DraftChange) -> CGRect? {
        guard
            let rect = Self.dirtyRect(
                from: change.before, to: change.after, magnification: magnification)
        else { return nil }
        let frame = state.frame
        return rect.offsetBy(dx: -frame.minX, dy: -frame.minY)
    }

    /// The part of the canvas, in its own points, that is drawn again when the draft goes from
    /// `before` to `after`, on a canvas whose picture is the whole screenshot; nil when it is not
    /// a change. It is what differs between the two
    /// (`AnnotationRedraw`) with room round it: the edge of a line is soft, so it reaches a
    /// pixel or two beyond where it is, and a pixel is more than a point when zoomed out.
    static func dirtyRect(
        from before: Annotation?, to after: Annotation?, magnification: CGFloat
    ) -> CGRect? {
        let region = AnnotationRedraw.region(from: before, to: after)
        guard !region.isNull else { return nil }
        let hasTip = [before, after].contains { $0?.style.textBackground == .callout }
        let room = 2 + (hasTip ? Self.selectionRoom + 16 : 2) / max(magnification, 0.01)
        let padding = EditorGeometry.canvasPadding
        return region.insetBy(dx: -room, dy: -room).offsetBy(dx: padding, dy: padding)
    }

    override func draw(_ dirtyRect: NSRect) {
        updateCropFlow()
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let picture = state.canvasPicture
        let frame = state.frame
        let offset = EditorCanvasGeometry.offset(forPicture: frame)
        let imageBounds = CGRect(origin: .zero, size: state.imageSize)

        // The points of the context are those of the screenshot: the annotations are where they
        // are on it, and the frame is the part of it that has its corner at the border's. The
        // frame is the picture, or the picture and the margin of its decoration.
        context.saveGState()
        context.translateBy(x: offset.dx, y: offset.dy)
        let outline = drawDecoration(around: picture, frame: frame, in: context)
        // The same clip as the picture that is saved, which has nothing outside the picture: not
        // where the screenshot goes on, and not in the border, and not past the corners that the
        // decoration rounds.
        if let outline {
            context.addPath(outline)
            context.clip()
        } else {
            context.clip(to: picture)
        }
        drawScreenshot(in: context, bounds: imageBounds)
        // The draft is on top of everything, so a mosaic that is being drawn hides all of it.
        let shown = state.draft.map { state.annotations + [$0] } ?? state.annotations
        // The pictures of mosaics that are gone, or never came to be, are let go, and so are the
        // pictures of the regions' effects that no region has any more.
        mosaics.keep(only: Set(shown.map(\.id)))
        mosaics.keepBases(for: shown)
        Renderer.draw(shown, in: context, mosaics: mosaics)
        if let area = state.cropSelection, state.watermark.isPresent {
            context.saveGState()
            context.clip(to: area)
            let visible = context.boundingBoxOfClipPath
            if !visible.isEmpty {
                WatermarkLayout.draw(state.watermark, picture: area, in: context, visible: visible)
            }
            context.restoreGState()
        } else {
            WatermarkLayout.draw(state.watermark, picture: watermarkPicture ?? picture, in: context)
        }
        drawAutoMarks(of: shown, in: context)
        if let chosen = state.cropSelection { drawCropDark(outside: chosen, in: context) }
        context.restoreGState()

        // The outline and the handles are not cut at the edge of the picture: what is at the edge
        // has handles that are half in the border.
        context.saveGState()
        context.translateBy(x: offset.dx, y: offset.dy)
        if let chosen = state.cropSelection { drawCropChoice(chosen, in: context) }
        if drawsSelection, let selected = state.chromeAnnotation {
            drawSelection(of: selected, in: context)
        }
        context.restoreGState()
    }

    /// What the decoration has behind the picture, when it is shown: the squares that show a
    /// transparent background, the background, and the shadow. The same function draws it into
    /// the picture that is saved. Returns the outline that the picture is cut to, nil when there
    /// is no decoration.
    private func drawDecoration(
        around picture: CGRect, frame: CGRect, in context: CGContext
    ) -> CGPath? {
        guard let decoration = state.shownDecoration else { return nil }
        let layout = state.decorationLayout
        if decoration.background == .transparent { drawSquares(in: frame, context: context) }
        let window = CropGeometry.pixels(of: picture, scale: shot.scale)
        DecorationRenderer.drawBackdrop(
            decoration, layout: layout, frame: frame,
            shadow: decorationCache.shadow(of: shot.image, window: window, layout: layout),
            cache: decorationCache, in: context)
        return DecorationRenderer.outline(of: picture, layout: layout)
    }

    /// The side of a square of the pattern that shows what is transparent, on the screen.
    private static let squareSide: CGFloat = 8
    private static let lightSquare = CGColor(
        srgbRed: 241 / 255, green: 241 / 255, blue: 244 / 255, alpha: 1)
    private static let darkSquare = CGColor(
        srgbRed: 212 / 255, green: 212 / 255, blue: 218 / 255, alpha: 1)

    /// Light and dark squares over `frame`, as large on the screen at every zoom: what a
    /// transparent background is, and what the picture that is saved has there, which is nothing.
    /// Only what can be drawn on is made.
    private func drawSquares(in frame: CGRect, context: CGContext) {
        let side = Self.squareSide / max(magnification, 0.01)
        let reachable = context.boundingBoxOfClipPath.intersection(frame)
        guard !reachable.isNull, !reachable.isEmpty else { return }
        context.saveGState()
        context.clip(to: frame)
        context.setFillColor(Self.lightSquare)
        context.fill(frame)
        let columns =
            Int(
                ((reachable.minX - frame.minX) / side).rounded(.down))...Int(
                ((reachable.maxX - frame.minX) / side).rounded(.up))
        let rows =
            Int(
                ((reachable.minY - frame.minY) / side).rounded(.down))...Int(
                ((reachable.maxY - frame.minY) / side).rounded(.up))
        var dark: [CGRect] = []
        for row in rows {
            for column in columns where (row + column) % 2 == 0 {
                dark.append(
                    CGRect(
                        x: frame.minX + CGFloat(column) * side,
                        y: frame.minY + CGFloat(row) * side, width: side, height: side))
            }
        }
        context.setFillColor(Self.darkSquare)
        context.fill(dark)
        context.restoreGState()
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

    /// The frame, the thin line and the handles of the annotation (M10.7), all as large on the
    /// screen at every zoom: what is drawn is in units of `1 / magnification`.
    private func drawSelection(of annotation: Annotation, in context: CGContext) {
        let unit = 1 / magnification
        ChromePainter.draw(
            ObjectChrome(
                of: annotation, unit: unit, typing: state.isEditingText,
                visible: state.calloutBounds, pointing: state.isPointingCallout),
            active: state.activeHandle,
            isPressed: state.isPressingHandle, unit: unit, style: chromeStyle(),
            in: context)
    }

    /// The handle that the mouse is on, or presses, changes: the part of the canvas round the
    /// selection is drawn again, and nothing else.
    private func activeHandleChanged() {
        let unit = 1 / magnification
        let reach = Self.selectionRoom * unit
        let rect: CGRect
        if state.tool == .crop {
            guard let chosen = state.cropSelection else { return }
            rect = chosen
        } else if drawsSelection, let selected = state.chromeAnnotation {
            rect = selected.paintedBounds
        } else {
            return
        }
        setNeedsDisplay(
            EditorCanvasGeometry.canvasRect(forImageRect: rect, picture: state.frame)
                .insetBy(dx: -reach, dy: -reach).intersection(bounds))
    }

    /// How far the frame and the handles of an annotation reach beyond what it paints, in
    /// points of the screen: the gap, the frame and its halo, a handle that is larger and its
    /// shadow, and the ends of a line that is short are pushed apart. A generous room: it is
    /// the part that is drawn again when a handle changes, not a measure.
    private static let selectionRoom: CGFloat = 32

    // MARK: What the crop tool has chosen

    /// How dark the picture is outside what the crop tool has chosen.
    private static let cropDarkOpacity: CGFloat = 0.5
    /// How far a change of the choice reaches round it, in points of the screen: a bracket that
    /// is thicker under the mouse, its dark line, the line of the choice and the soft edge of a
    /// line.
    private static let cropChoiceRoom: CGFloat = 12

    /// The picture, half dark, but for `chosen`. The context is cut to the picture.
    private func drawCropDark(outside chosen: CGRect, in context: CGContext) {
        context.setFillColor(CGColor(gray: 0, alpha: Self.cropDarkOpacity))
        context.addRect(state.canvasPicture)
        context.addRect(chosen)
        // What the two have in common is not filled: it is the hole.
        context.fillPath(using: .evenOdd)
    }

    /// The line round `chosen`, and the brackets and the bars on it: the marks of a region, the
    /// same as those of a capture and of the editing of a selection (M10.7), as large on the
    /// screen at every zoom. A mark that would be cut off by the edge of the canvas is drawn
    /// inside the choice.
    private func drawCropChoice(_ chosen: CGRect, in context: CGContext) {
        let unit = 1 / magnification
        let style = chromeStyle()
        ChromePainter.drawLine(of: chosen, unit: unit, style: style, in: context)
        let offset = EditorCanvasGeometry.offset(forPicture: state.frame)
        let visible = bounds.offsetBy(dx: -offset.dx, dy: -offset.dy)
        ChromePainter.draw(
            FrameChrome(
                region: chosen, unit: unit, limits: visible, active: state.activeHandle,
                boost: style.markBoost), style: style, in: context)
    }

    private func cropSelectionChanged(_ change: EditorState.CropSelectionChange) {
        updateCropFlow()
        guard
            let rect = Self.cropSelectionDirtyRect(
                from: change.before, to: change.after, picture: state.frame,
                magnification: magnification)
        else { return }
        setNeedsDisplay(rect.intersection(bounds))
    }

    /// The part of the canvas, in its own points, that is drawn again when what the crop tool
    /// has chosen goes from `before` to `after`; nil when it is not a change. When the choice
    /// comes or goes, the dark does with it, over all of the picture; when it moves or changes
    /// size, it is what the two of them reach.
    static func cropSelectionDirtyRect(
        from before: CGRect?, to after: CGRect?, picture: CGRect, magnification: CGFloat
    ) -> CGRect? {
        guard before != after else { return nil }
        let changed: CGRect
        if let before, let after {
            changed = before.union(after)
        } else {
            changed = picture
        }
        let room = cropChoiceRoom / max(magnification, 0.01)
        return EditorCanvasGeometry.canvasRect(forImageRect: changed, picture: picture)
            .insetBy(dx: -room, dy: -room)
    }

    // MARK: The picture

    /// The picture is cut, or the cut is taken back or made again. The canvas becomes as large as
    /// the new picture, and what is on the screen stays where it is: the visible part of the
    /// canvas moves as the corner of the picture does, as far as the canvas allows. In a fit the
    /// zoom has changed already, and the canvas is in the middle of the window.
    private func pictureChanged(_ change: EditorState.PictureChange) {
        // Before the size changes: the clip view moves the visible part as it does.
        let scrollView = enclosingScrollView
        // On reopening, include the empty space around a centered small crop. Otherwise
        // its top left jumps to the top left of the viewport on a long screenshot.
        let visible =
            state.tool == .crop ? scrollView?.contentView.bounds : scrollView?.documentVisibleRect
        setFrameSize(EditorCanvasGeometry.canvasSize(forPicture: change.after))
        needsDisplay = true
        guard let scrollView, let visible else { return }
        let origin = EditorCanvasGeometry.visibleOrigin(
            visible.origin, visibleSize: visible.size, afterPictureChangeFrom: change.before,
            to: change.after)
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    // MARK: Accessibility

    /// The picture is one thing for VoiceOver, except while a text is typed: its text view is
    /// then one, and has to be reached.
    override func isAccessibilityElement() -> Bool { textView == nil }

    override func accessibilityRole() -> NSAccessibility.Role? { .image }

    /// The size is that of what is copied and saved, in pixels: the picture with its decoration
    /// when it has one.
    override func accessibilityLabel() -> String? {
        let pixels = state.outputPixelSize
        return EditorText.canvasAccessibilityLabel(
            pixelWidth: Int(pixels.width), pixelHeight: Int(pixels.height),
            annotationCount: state.annotations.count)
    }
}
