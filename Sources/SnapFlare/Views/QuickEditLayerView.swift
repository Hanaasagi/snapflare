import AppKit
import Combine
import SwiftUI

/// A hosting view that tells when it wants another size, and takes the first click.
final class QuickEditHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onSizeChange?()
    }

    /// A click on a control of a window that is not the key window takes the first click like any
    /// other.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }
}

/// The view that holds the part of the picture that is the selection, and cuts it off there.
///
/// Its frame is the selection, and its own origin is where the selection is in the picture, so
/// that what it holds does not move with it: the canvas of the whole picture is put at its place
/// once, and the selection that is dragged over it is a window on it. A canvas that is not drawn
/// again when the selection changes is why the drag of a selection is as light as it was before
/// there was anything on it.
///
/// The picture of a window can be shown smaller than it is. The frame is then smaller than the
/// bounds, in proportion, which makes everything that the view holds smaller by as much: the
/// canvas and the text that is typed in it are the picture's own, in its own points.
final class QuickEditClipView: NSView {
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Makes the view the window on the selection: `region` is where it is in the parent, and
    /// `pictureRegion` is what it is, in the points of the picture that the view holds.
    func show(region: CGRect, of pictureRegion: CGRect) {
        frame = region
        bounds = pictureRegion
    }
}

/// The size of the selection in a box over the picture, for when there is no room for it outside the
/// selection. The label of the picture under the layer is then inside the selection, and the
/// picture of the display with its annotations, which is opaque, covers it: it is drawn here, once
/// more, with the same look and in the same place (`SelectionPictureView`).
final class QuickEditSizeLabelView: NSView {
    /// The words that are shown, which are the last that were.
    private(set) var string = ""

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor =
            NSColor.black.withAlphaComponent(SelectionPictureView.labelBackgroundOpacity).cgColor
        layer?.cornerRadius = SelectionPictureView.labelCornerRadius
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The label is a picture: the mouse is the business of the layer under which it is.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private static func attributed(_ string: String) -> NSAttributedString {
        NSAttributedString(
            string: string,
            attributes: [.font: SelectionPictureView.labelFont, .foregroundColor: NSColor.white])
    }

    /// The size of the box that holds `string`: the text and the room round it.
    static func boxSize(for string: String) -> CGSize {
        let measured = attributed(string).size()
        let padding = SelectionPictureView.labelPadding
        return CGSize(
            width: measured.width.rounded(.up) + 2 * padding.width,
            height: measured.height.rounded(.up) + 2 * padding.height)
    }

    /// Shows `string` in a box that is `frame`, which `boxSize(for:)` measured.
    func show(_ string: String, in frame: CGRect) {
        self.string = string
        self.frame = frame
        isHidden = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let padding = SelectionPictureView.labelPadding
        Self.attributed(string).draw(at: CGPoint(x: padding.width, y: padding.height))
    }
}

/// The eight handles of the selection: white squares with a line in the accent color, as those of
/// the crop of the editor. They are views of their own that are moved, and are not drawn: a
/// selection that is dragged moves them at every step, over the whole display.
final class QuickEditHandlesView: NSView {
    /// The side of a handle on the screen, in points: the same as on the canvas.
    static let side: CGFloat = 8

    private var dots: [(handle: AnnotationHandle, view: NSView)] = []

    /// The selection the handles are on, in the points of the display, y down.
    var region: CGRect = .zero {
        didSet {
            guard region != oldValue else { return }
            place()
        }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for position in CropGeometry.handlePositions(of: .zero) {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.borderWidth = 1.5
            dot.layer?.cornerRadius = 1
            addSubview(dot)
            dots.append((position.handle, dot))
        }
        recolor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The mouse is the business of the layer under which the handles are.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        recolor()
    }

    private func place() {
        let side = Self.side
        let positions = CropGeometry.handlePositions(of: region)
        for (handle, view) in dots {
            guard let position = positions.first(where: { $0.handle == handle })?.position else {
                continue
            }
            view.frame = CGRect(
                x: position.x - side / 2, y: position.y - side / 2, width: side, height: side)
        }
    }

    /// The colors of a layer are fixed values: they are worked out in the appearance the view has.
    private func recolor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for (_, view) in dots {
                view.layer?.backgroundColor = CGColor(gray: 1, alpha: 1)
                view.layer?.borderColor = NSColor.controlAccentColor.cgColor
            }
        }
    }
}

/// What the bar is taken hold of by: a transparent view over the handle at its left end, which
/// reports how far the mouse has gone since it went down (F-014). It is a view of AppKit and not a
/// gesture of the bar's SwiftUI: the bar moves with the drag, and the distance has to be counted
/// in the window, which does not move.
final class QuickEditGripView: NSView {
    /// How far the mouse has gone since it was pressed, in points, down being positive.
    var onMove: ((CGSize) -> Void)?
    var onEnd: (() -> Void)?

    private var pressedAt: NSPoint?

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        pressedAt = event.locationInWindow
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressedAt else { return }
        let now = event.locationInWindow
        // The window counts up from its bottom, the display from its top.
        onMove?(CGSize(width: now.x - start.x, height: start.y - now.y))
    }

    override func mouseUp(with event: NSEvent) {
        guard pressedAt != nil else { return }
        pressedAt = nil
        window?.invalidateCursorRects(for: self)
        onEnd?()
    }
}

/// The layer of the editing of a selection in place (M10.5, F-014, ADR-042): what is over the
/// picture of one display, from the picture of the selection that the tools work on, to the bar
/// and the card. It is the one view that takes the mouse, and says what it does to the
/// controller; it draws what the controller's layout says, when that changes.
///
/// From the back to the front:
/// - the clip, which is the selection, with the canvas of the editor in it: the whole picture, the
///   display's at 100% or a window's at the size it is shown at (M10.6, ADR-044), with the
///   annotations on it, drawn once and cut off by the clip;
/// - the size of the selection, for when the label of the picture under the layer, which is inside
///   the selection, is covered by the picture of the selection;
/// - the handles of the selection;
/// - the bar and the card of the attributes, which are SwiftUI in hosting views of their own,
///   and the handle that the bar is carried by.
///
/// The views are the panel's, not windows of their own: the bar and the card are clicked in a
/// panel that is not the front one, without taking the keyboard from the text that is being
/// typed (probe on macOS 26.6.2, `workflow-tools/probes/2026-12-13-quick-edit-overlay.swift`).
@MainActor
final class QuickEditLayerView: NSView {
    /// Called with every layout that is put on the views, for the picture under them to be lit
    /// where the selection is.
    var onLayout: ((QuickEditLayout) -> Void)?

    private let controller: QuickEditController
    private let locale: Locale
    private let clip = QuickEditClipView(frame: .zero)
    private let canvas: EditorCanvasView
    private let handles = QuickEditHandlesView(frame: .zero)
    private let sizeLabel = QuickEditSizeLabelView(frame: .zero)
    private let bar: QuickEditHostingView<AnyView>
    private let grip = QuickEditGripView(frame: .zero)
    private let card: QuickEditHostingView<AnyView>
    private let cardAppearance = AttributeLayerAppearance()
    private let cursorKeeper: CursorKeeper
    private var shownCursor: EditorCursor?
    private var ownAreas: [NSTrackingArea] = []
    private var subscriptions: Set<AnyCancellable> = []
    private var isMeasuring = false

    /// - Parameters:
    ///   - controller: What the mouse and the keyboard are told to.
    ///   - locale: The language of the bar and the card.
    ///   - cursorKeeper: What sets the cursor. A test passes one with its own timer.
    init(
        controller: QuickEditController, locale: Locale = .current,
        cursorKeeper: CursorKeeper = CursorKeeper()
    ) {
        self.controller = controller
        self.locale = locale
        self.cursorKeeper = cursorKeeper
        let state = controller.state
        canvas = EditorCanvasView(shot: controller.shot, state: state, handlesPointer: false)
        bar = QuickEditHostingView(
            rootView: AnyView(
                QuickEditBar(
                    state: state, onCancel: { [weak controller] in controller?.cancel() },
                    onConfirm: { [weak controller] in controller?.confirm() },
                    onToolFrames: { [weak controller] frames in
                        controller?.setToolFrames(frames)
                    }
                )
                .environment(\.locale, locale)))
        card = QuickEditHostingView(
            rootView: AnyView(
                AttributeLayerContent(state: state, appearance: cardAppearance)
                    .environment(\.locale, locale)))
        super.init(frame: CGRect(origin: .zero, size: controller.display.frame.size))

        // The picture of the display is at the origin of the display, wherever the canvas puts
        // it in itself.
        let offset = EditorCanvasGeometry.offset(forPicture: state.frame)
        canvas.frame.origin = CGPoint(x: -offset.dx, y: -offset.dy)
        clip.addSubview(canvas)
        addSubview(clip)
        addSubview(sizeLabel)
        addSubview(handles)
        addSubview(bar)
        addSubview(grip)
        addSubview(card)
        bar.wantsLayer = true
        card.wantsLayer = true
        Self.lift(bar)
        Self.lift(card)
        card.isHidden = true
        sizeLabel.isHidden = true

        grip.toolTip = Self.gripName(locale: locale)
        grip.setAccessibilityElement(true)
        grip.setAccessibilityRole(.button)
        grip.setAccessibilityLabel(Self.gripName(locale: locale))
        grip.onMove = { [weak controller] translation in controller?.barDragged(by: translation) }
        grip.onEnd = { [weak controller] in controller?.barDragEnded() }

        bar.onSizeChange = { [weak self] in self?.measureSoon() }
        card.onSizeChange = { [weak self] in self?.measureSoon() }
        measure()

        controller.layoutChanged
            .sink { [weak self] in
                MainActor.assumeIsolated { self?.applyLayout() }
            }
            .store(in: &subscriptions)
        applyLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The name of the handle of the bar: its tooltip, and what VoiceOver says.
    private static func gripName(locale: Locale) -> String {
        String(
            localized: "quickEdit.grip", defaultValue: "Move the toolbar",
            bundle: .snapflare(matching: locale), locale: locale)
    }

    /// A shadow under a view that is over the picture, which follows what the view shows: the
    /// card with its caret has one that is the shape of the card with its caret.
    private static func lift(_ view: NSView) {
        guard let layer = view.layer else { return }
        layer.shadowColor = CGColor(gray: 0, alpha: 1)
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: -2)
    }

    // MARK: Layout

    /// Tells the controller how large the bar and the card are.
    private func measure() {
        isMeasuring = false
        let barSize = bar.fittingSize
        if barSize.width > 0, barSize.height > 0 {
            if bar.frame.size != barSize { bar.frame.size = barSize }
            controller.setBarSize(barSize)
        }
        let cardSize = card.fittingSize
        if card.frame.size != cardSize { card.frame.size = cardSize }
        controller.setCardSize(cardSize)
    }

    /// A hosting view is another size, in the middle of a change of what it holds: it is measured
    /// in the next turn of the main loop, when the change is done. A tool with other attributes
    /// is a card of another width.
    private func measureSoon() {
        guard !isMeasuring else { return }
        isMeasuring = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.measure() }
        }
    }

    /// Puts the views where the controller says.
    private func applyLayout() {
        let layout = controller.layout
        clip.show(region: layout.region, of: layout.pictureRegion)
        placeSizeLabel(for: layout)
        handles.region = layout.region
        if let frame = layout.bar {
            bar.isHidden = false
            grip.isHidden = false
            bar.frame = frame
            grip.frame = QuickEditBar.gripFrame.offsetBy(dx: frame.minX, dy: frame.minY)
        } else {
            bar.isHidden = true
            grip.isHidden = true
        }
        if let placement = layout.card {
            cardAppearance.edge = placement.edge
            cardAppearance.caretX = placement.caretX
            card.frame = placement.frame
            card.isHidden = false
        } else {
            card.isHidden = true
        }
        onLayout?(layout)
    }

    /// The picture under the layer puts the size of the selection outside it, above or below, and
    /// inside it, in the corner, when there is no room outside (`SelectionGeometry.labelFrame`).
    /// The picture of the selection covers that label, so the one that is inside is drawn here, in
    /// the same place.
    private func placeSizeLabel(for layout: QuickEditLayout) {
        let region = layout.region
        // The size is the size of what is saved, not of what is on the screen: the picture of a
        // window that is shown smaller has the size it has.
        let words = SelectionText.sizeLabel(for: layout.pictureRegion.size, locale: locale)
        let box = QuickEditSizeLabelView.boxSize(for: words)
        let height = bounds.height
        let scale = controller.displayScale
        let placed = SelectionGeometry.labelFrame(
            for: QuickEditGeometry.flipped(region, in: height), labelSize: box,
            in: CGRect(origin: .zero, size: bounds.size))
        // On a pixel, as the picture has it.
        let snapped = CGRect(
            x: (placed.minX * scale).rounded() / scale, y: (placed.minY * scale).rounded() / scale,
            width: placed.width, height: placed.height)
        let frame = QuickEditGeometry.flipped(snapped, in: height)
        if frame.intersects(region) {
            sizeLabel.show(words, in: frame)
        } else {
            sizeLabel.isHidden = true
        }
    }

    // MARK: View behavior

    override var isFlipped: Bool { true }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// Every point of the display is this view's, but for the bar and the card with their
    /// buttons, the handle of the bar, and the text that is being typed, which take what is on
    /// them. The canvas, the handles and the clip only draw.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        guard bounds.contains(local) else { return nil }
        if !grip.isHidden, grip.frame.contains(local) { return grip }
        if !card.isHidden, card.frame.contains(local) { return card.hitTest(local) ?? card }
        if !bar.isHidden, bar.frame.contains(local) { return bar.hitTest(local) ?? bar }
        if let hit = clip.hitTest(local), hit is EditorTextView { return hit }
        return self
    }

    // MARK: Cursor

    /// The system says that the cursor may have changed: the mouse came into the view, or the app
    /// came to the front with the mouse in it. What is set once is taken back at the start of a
    /// session, so it is held for a moment (`CursorKeeper`).
    override func cursorUpdate(with event: NSEvent) {
        showCursor(for: event, forced: true)
    }

    private func showCursor(for event: NSEvent, forced: Bool = false) {
        let point = convert(event.locationInWindow, from: nil)
        let cursor = cursor(at: point, option: event.modifierFlags.contains(.option))
        guard forced || cursor != shownCursor else { return }
        shownCursor = cursor
        cursorKeeper.hold(cursor.cursor)
    }

    private func cursor(at point: CGPoint, option: Bool) -> EditorCursor {
        if controller.isDraggingBar { return .closedHand }
        if !grip.isHidden, grip.frame.contains(point) { return .openHand }
        if !bar.isHidden, bar.frame.contains(point) { return .arrow }
        if !card.isHidden, card.frame.contains(point) { return .arrow }
        return controller.cursor(at: point, option: option)
    }

    /// Lets go of the cursor, when the session is over.
    func releaseCursor() {
        cursorKeeper.release()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in ownAreas { removeTrackingArea(area) }
        // As the layer of the choosing has them: the moves in any state of the app, and the cursor
        // update in an area of its own, which does not go with `.activeAlways`.
        let moves = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self,
            userInfo: nil)
        let updates = NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .activeInActiveApp, .inVisibleRect], owner: self,
            userInfo: nil)
        ownAreas = [moves, updates]
        for area in ownAreas { addTrackingArea(area) }
    }

    // MARK: Events

    override func mouseMoved(with event: NSEvent) {
        showCursor(for: event)
    }

    override func mouseDown(with event: NSEvent) {
        // A click with Control held is a right click, which gives up.
        if event.modifierFlags.contains(.control) {
            controller.cancel()
            return
        }
        controller.pointerDown(
            at: point(of: event), clickCount: event.clickCount,
            option: event.modifierFlags.contains(.option))
        showCursor(for: event)
    }

    override func mouseDragged(with event: NSEvent) {
        controller.pointerDragged(
            to: point(of: event), constrained: event.modifierFlags.contains(.shift))
        showCursor(for: event)
    }

    override func mouseUp(with event: NSEvent) {
        controller.pointerUp(
            at: point(of: event), constrained: event.modifierFlags.contains(.shift))
        showCursor(for: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        controller.cancel()
    }

    // The rest of the right button and the other buttons do nothing. They are taken here so that
    // they do not travel up the responder chain.

    override func rightMouseDragged(with event: NSEvent) {}

    override func rightMouseUp(with event: NSEvent) {}

    override func otherMouseDown(with event: NSEvent) {}

    override func otherMouseDragged(with event: NSEvent) {}

    override func otherMouseUp(with event: NSEvent) {}

    /// ⌥ is a change of what the mouse does inside the selection, which the cursor shows.
    override func flagsChanged(with event: NSEvent) {
        showCursor(for: event)
    }

    /// The keys go to the controller. A key nobody handles is not passed on, because that beeps.
    override func keyDown(with event: NSEvent) {
        _ = controller.handle(EditorKeyEvent(event))
    }

    /// Where the event happened, in the points of the display with the origin at its top left.
    private func point(of event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }
}
