import AppKit
import Combine
import OSLog
import SwiftUI

#if DEBUG
    import os

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")
#endif

#if DEBUG
    private let quickEditLog = Logger(
        subsystem: "io.github.hanaasagi.snapflare", category: "quickedit")
#endif

/// A hosting view that tells when it wants another size, and takes the first click.
final class QuickEditHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?
    /// Called after the hosting view's layout pass committed its content: adopts the committed
    /// size for changes the pre-layout placement does not track (locale, content width).
    var onLayout: (() -> Void)?
    /// Called at the start of the layout pass, before super.layout() lays the new content out:
    /// the owner places the new frame here so the content is never laid into the previous frame.
    var onBeforeLayout: (() -> Void)?

    override func layout() {
        #if DEBUG
            quickEditLog.info(
                "hosting layout begin frame=\(self.frame.debugDescription, privacy: .public)")
        #endif
        onBeforeLayout?()
        super.layout()
        #if DEBUG
            quickEditLog.info(
                "hosting layout end fitting=\(self.fittingSize.width, format: .fixed(precision: 1))x\(self.fittingSize.height, format: .fixed(precision: 1)) frame=\(self.frame.debugDescription, privacy: .public)"
            )
        #endif
        onLayout?()
    }

    override func invalidateIntrinsicContentSize() {
        // Deliberately not calling super: AppKit would resize the hosting view itself about its
        // old centre when SwiftUI commits a new ideal size, a frame before our placement catches
        // up. The frame is ours; onSizeChange measures and places in the same turn.
        #if DEBUG
            quickEditLog.info(
                "intrinsic invalidated fitting=\(self.fittingSize.width, format: .fixed(precision: 1))x\(self.fittingSize.height, format: .fixed(precision: 1)) frame=\(self.frame.debugDescription, privacy: .public)"
            )
        #endif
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

/// The marks over the picture of the editing of a selection (M10.7): the brackets and the bars
/// of the selection, white round it, and the frame, the round handles and the thin line of the
/// annotation that is selected, which can be round the selection as well as in it. The look is
/// that of `ChromePainter`, which draws the same on the canvas of the editor; the geometry is
/// `FrameChrome` and `ObjectChrome`.
///
/// They are shape layers that are given new paths, and are not drawn: a selection that is
/// dragged changes them at every step, over the whole display, and a view that was drawn again
/// each time would have a picture as large as the display to keep and to fill (ADR-017).
///
/// What is in a layer is in the geometry of Core Animation, with the origin at the bottom left,
/// whether the view that has it is flipped or not: a layer that is a part of a flipped view is
/// placed by the flip, and what it holds is not turned over by it. The geometry of the display
/// has the origin at the top left, so every path is flipped once here, by `toLayer`.
final class QuickEditHandlesView: NSView {
    /// How long the marks of the selection take to come and to go, when an annotation takes
    /// the place of the selection as the active box, or gives it back.
    static let fadeDuration: CFTimeInterval = 0.1

    /// The selection that the marks are on, in the points of the display, y down.
    private(set) var region: CGRect = .zero
    /// The brackets and the bars that are shown; nil while there are none.
    private(set) var marks: FrameChrome?
    /// The frame, the handles and the thin line of the annotation that is selected, in the
    /// points of the picture; nil while there are none.
    private(set) var object: ObjectChrome?
    /// What the colors and the widths are worked out from. The system's own, unless a test or a
    /// preview says otherwise; what is shown is shown again in the new one.
    var style: ChromePainter.Style? {
        didSet { showAgain() }
    }

    /// The brackets and the bars: the dark line round them, which is cut where it would be over
    /// the selection, the same where a mark is inside it, and the white.
    private let markGroup = CALayer()
    private let markKeyline = CAShapeLayer()
    private let markKeylineCut = CAShapeLayer()
    private let markKeylineInside = CAShapeLayer()
    private let markFill = CAShapeLayer()
    /// The annotation: a frame with its halo, the thin line, and up to four round handles.
    private let objectGroup = CALayer()
    private let halo = CAShapeLayer()
    private let frameLine = CAShapeLayer()
    private let hairline = CAShapeLayer()
    /// The dashed guide from the middle of the chord to the middle handle of a bent arrow.
    private let tether = CAShapeLayer()
    private let discs = (0..<4).map { _ in CAShapeLayer() }
    /// The blue flow round the selection (F-024), under the marks.
    private let flow = SelectionFlowDriver()
    /// The phase handed off from the session's drag selection, if any (F-024).
    var initialFlowPhase: CGFloat?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        guard let root = layer else { return }
        root.masksToBounds = false

        markKeyline.mask = markKeylineCut
        markKeylineCut.fillRule = .evenOdd
        markKeylineCut.fillColor = CGColor(gray: 0, alpha: 1)
        for keyline in [markKeyline, markKeylineInside] {
            keyline.fillColor = nil
            keyline.lineJoin = .miter
            keyline.lineWidth = 2
            markGroup.addSublayer(keyline)
        }
        markFill.fillColor = CGColor(gray: 1, alpha: 1)
        markGroup.addSublayer(markFill)
        markGroup.opacity = 0
        markGroup.name = "marks"
        root.addSublayer(markGroup)
        root.insertSublayer(flow.layer, below: markGroup)

        for shape in [halo, frameLine] {
            shape.fillColor = nil
            shape.lineJoin = .miter
            objectGroup.addSublayer(shape)
        }
        hairline.lineCap = .round
        hairline.lineJoin = .round
        objectGroup.addSublayer(hairline)
        tether.fillColor = nil
        tether.lineCap = .round
        objectGroup.addSublayer(tether)
        for disc in discs {
            disc.shadowColor = CGColor(gray: 0, alpha: 1)
            disc.shadowOpacity = 0.3
            disc.shadowRadius = 1
            disc.shadowOffset = .zero
            objectGroup.addSublayer(disc)
        }
        objectGroup.isHidden = true
        root.addSublayer(objectGroup)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The mouse is the business of the layer under which the marks are.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        showAgain()
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed { showAgain() }
    }

    private func showAgain() {
        guard let shown else { return }
        show(shown.layout, pictureFrame: shown.pictureFrame, zoom: shown.zoom)
    }

    /// The points of the display, with the origin at its top left, as points of a layer.
    private var flip: CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
    }

    /// What was shown last, to be shown again in another appearance.
    private var shown: (layout: QuickEditLayout, pictureFrame: CGRect, zoom: CGFloat)?

    /// Shows what `layout` says is on the selection and round it. `pictureFrame` is where the
    /// picture is on the display, and `zoom` how much larger it is shown than it is: the
    /// annotation is in the points of the picture.
    func show(_ layout: QuickEditLayout, pictureFrame: CGRect, zoom: CGFloat) {
        shown = (layout, pictureFrame, zoom)
        region = layout.region
        updateFlow(layout)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let style = self.style ?? ChromePainter.Style.system
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            showMarks(of: layout, style: style)
            showObject(layout.object, pictureFrame: pictureFrame, zoom: zoom, style: style)
            CATransaction.commit()
        }
        fade(markGroup, toVisible: marks != nil)
    }

    /// Maps the editing state onto the flow (F-024): it plays while the selection is visible —
    /// idle, dragged or annotated — and only reduced motion stills it.
    private func updateFlow(_ layout: QuickEditLayout) {
        // The flow animates only on screen; offscreen (a Preview or a test render) it stays still.
        guard window != nil else {
            flow.disappear()
            return
        }
        flow.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        flow.update(
            rect: layout.region.applying(flip), visible: true, handoffPhase: initialFlowPhase)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { flow.disappear() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncFlowBacking()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncFlowBacking()
    }

    /// Sublayers do not inherit the backing scale; match it so the flow is crisp on Retina.
    private func syncFlowBacking() {
        flow.setBackingScale(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
    }

    // MARK: The selection

    private func showMarks(of layout: QuickEditLayout, style: ChromePainter.Style) {
        guard layout.showsFrameMarks else {
            marks = nil
            return
        }
        let chrome = FrameChrome(
            region: layout.region, unit: 1, limits: bounds, active: layout.activeMark,
            boost: style.markBoost)
        marks = chrome

        let outside = CGMutablePath()
        let inside = CGMutablePath()
        let fill = CGMutablePath()
        let flip = flip
        func add(_ outline: [CGPoint]) {
            fill.addLines(between: outline, transform: flip)
            fill.closeSubpath()
            let keyline = chrome.isOutside(outline) ? outside : inside
            keyline.addLines(between: outline, transform: flip)
            keyline.closeSubpath()
        }
        for bracket in chrome.brackets { add(bracket.outline) }
        for bar in chrome.bars { add(bar.outline) }

        let keyline = CGColor(gray: 0, alpha: style.increasesContrast ? 0.8 : 0.42)
        let cut = CGMutablePath()
        cut.addRect(bounds.insetBy(dx: -64, dy: -64), transform: flip)
        cut.addRect(layout.region, transform: flip)
        for (shape, path) in [
            (markKeyline, outside), (markKeylineInside, inside), (markFill, fill),
        ] {
            shape.frame = bounds
            shape.path = path
        }
        markKeyline.strokeColor = keyline
        markKeylineInside.strokeColor = keyline
        markKeylineCut.frame = markKeyline.bounds
        markKeylineCut.path = cut
        markGroup.frame = bounds
    }

    // MARK: The annotation

    private func showObject(
        _ shownObject: QuickEditObject?, pictureFrame: CGRect, zoom: CGFloat,
        style: ChromePainter.Style
    ) {
        guard let shownObject else {
            object = nil
            objectGroup.isHidden = true
            return
        }
        let unit = 1 / zoom
        let chrome = ObjectChrome(
            of: shownObject.annotation, unit: unit, typing: shownObject.typing,
            visible: shownObject.visible,
            pointing: shownObject.isPressed && shownObject.activeHandle == .calloutTip)
        object = chrome
        objectGroup.isHidden = false
        objectGroup.frame = bounds
        // The points of the picture as points of a layer: where the picture is on the display,
        // and then the flip.
        var toLayer = CGAffineTransform(translationX: pictureFrame.minX, y: pictureFrame.minY)
            .scaledBy(x: zoom, y: zoom).concatenating(flip)
        func inLayer(_ point: CGPoint) -> CGPoint { point.applying(toLayer) }

        for shape in [halo, frameLine, hairline, tether] + discs { shape.frame = bounds }

        if let frame = chrome.frame {
            let path = CGPath(rect: frame, transform: &toLayer)
            let line: CGFloat = style.increasesContrast ? 2 : 1
            let edge: CGFloat = style.increasesContrast ? 1.5 : 1
            halo.isHidden = false
            frameLine.isHidden = false
            halo.path = path
            halo.strokeColor = CGColor(gray: 1, alpha: style.increasesContrast ? 1 : 0.85)
            halo.lineWidth = line + 2 * edge
            frameLine.path = path
            frameLine.strokeColor = style.accent
            frameLine.lineWidth = line
        } else {
            halo.isHidden = true
            frameLine.isHidden = true
        }

        if chrome.path.isEmpty {
            hairline.isHidden = true
        } else {
            hairline.isHidden = false
            let width = style.hairlineWidth
            let path = CGMutablePath()
            if chrome.path.count == 1 {
                let center = inLayer(chrome.path[0])
                path.addEllipse(
                    in: CGRect(
                        x: center.x - width / 2, y: center.y - width / 2, width: width,
                        height: width))
                hairline.fillColor = style.accent
                hairline.strokeColor = nil
            } else {
                path.addLines(between: chrome.path.map(inLayer))
                hairline.fillColor = nil
                hairline.strokeColor = style.accent
                hairline.lineWidth = width
            }
            hairline.path = path
        }

        if let guide = chrome.tether {
            let path = CGMutablePath()
            path.move(to: inLayer(guide.from))
            path.addLine(to: inLayer(guide.to))
            tether.isHidden = false
            tether.path = path
            tether.strokeColor = style.accent
            tether.lineWidth = style.hairlineWidth
            let dash = SelectionChrome.bendTetherDash
            tether.lineDashPattern = [NSNumber(value: Double(dash)), NSNumber(value: Double(dash))]
        } else {
            tether.isHidden = true
        }

        let ring: CGFloat = style.increasesContrast ? 2 : 1.5
        for (index, disc) in discs.enumerated() {
            guard index < chrome.handles.count else {
                disc.isHidden = true
                continue
            }
            let handle = chrome.handles[index]
            let isActive = handle.handle == shownObject.activeHandle
            let isPressed = isActive && shownObject.isPressed
            let diameter = (handle.diameter + (isActive ? 2 * unit : 0)) * zoom
            let center = inLayer(handle.center)
            let outer = CGRect(
                x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter,
                height: diameter)
            disc.isHidden = false
            disc.path = CGPath(ellipseIn: outer.insetBy(dx: ring / 2, dy: ring / 2), transform: nil)
            disc.shadowPath = CGPath(ellipseIn: outer, transform: nil)
            disc.fillColor = isPressed ? style.accent : CGColor(gray: 1, alpha: 1)
            disc.strokeColor = isPressed ? CGColor(gray: 1, alpha: 1) : style.accent
            disc.lineWidth = ring
        }
    }

    // MARK: Fading

    /// Takes `layer` to visible or invisible, in `fadeDuration` unless the user has asked for
    /// less motion.
    private func fade(_ layer: CALayer, toVisible visible: Bool) {
        let target: Float = visible ? 1 : 0
        guard layer.opacity != target else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        CATransaction.setAnimationDuration(Self.fadeDuration)
        layer.opacity = target
        CATransaction.commit()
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
    /// What the hover tooltip says (M12.5); nil for none.
    var tip: String?

    private var pressedAt: NSPoint?
    private var tipArea: NSTrackingArea?

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tipArea { removeTrackingArea(tipArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        tipArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard let tip, let window else { return }
        ToolTipWindow.show(text: tip, anchor: window.convertToScreen(convert(bounds, to: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        ToolTipWindow.hide()
    }

    override func mouseDown(with event: NSEvent) {
        ToolTipWindow.hide()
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
///   and the handle that the bar is carried by;
/// - the badges of the QR codes of the selection, the line round the one that the pointer is on,
///   and its card (M11.3): over the bar, so that a card that comes up over it is read. A badge is
///   not where the bar or the card of the attributes is.
///
/// The views are the panel's, not windows of their own: the bar and the card are clicked in a
/// panel that is not the front one, without taking the keyboard from the text that is being
/// typed (probe on macOS 26.6.2, `workflow-tools/probes/2026-12-13-quick-edit-overlay.swift`).
@MainActor
final class QuickEditLayerView: NSView {
    /// Called with every layout that is put on the views, for the picture under them to be lit
    /// where the selection is.
    var onLayout: ((QuickEditLayout) -> Void)?

    /// The look of the marks and of the frame of the annotation: the system's own while it is
    /// nil. A preview puts in its own, for Increase Contrast.
    var chromeStyle: ChromePainter.Style? {
        get { handles.style }
        set { handles.style = newValue }
    }

    private let controller: QuickEditController
    private let locale: Locale
    private let clip = QuickEditClipView(frame: .zero)
    private let canvas: EditorCanvasView
    private let handles = QuickEditHandlesView(frame: .zero)
    private let sizeLabel = QuickEditSizeLabelView(frame: .zero)
    private let bar: QuickEditHostingView<AnyView>
    private let grip = QuickEditGripView(frame: .zero)
    private let card: QuickEditHostingView<AnyView>
    /// The card's content, kept so a fresh sizing view can read the state as it is now.
    private let cardRoot: AnyView
    /// The badges, the line and the card of the QR codes of the picture.
    let qrOverlay: QRCodeOverlayView
    /// The veil, the capsule and the note of the automatic mosaic over the selection (M11.7).
    let autoOverlay: AutoMosaicOverlayView
    /// What the card is told of where it is: the edge it has the caret on, and where the tip is.
    /// Read by the tests.
    let cardAppearance = AttributeLayerAppearance()
    private let cursorKeeper: CursorKeeper
    private var shownCursor: EditorCursor?
    /// Where the pointer was last seen, in the layer: what the cursor is worked out for when
    /// there is no event to say where it is.
    private var lastPointer: CGPoint?
    /// The control of the card that last told the layer about the cursor, for a drag of it.
    private weak var cursorClaimant: (any CursorClaimant)?
    /// Whether the session is over (`releaseCursor()`): nothing sets the cursor after it.
    private var isReleased = false
    private var ownAreas: [NSTrackingArea] = []
    private var subscriptions: Set<AnyCancellable> = []
    /// Whether `settle` is waiting for the main loop (`settleSoon`).
    private var isSettling = false
    /// Whether the press that is going on came up to the layer from the bar, the handle or a card
    /// that is over the picture: it is not told to the controller, nor is what follows it.
    private var pressIsOnControls = false
    /// The card target the last measure saw. An apply that meets a new target measures first, so
    /// no frame is placed with the previous card's size (the editor's refresh does the same).
    private var measuredAttributes: EditorAttributes?
    private var placedAttributes: EditorAttributes?
    private var placedDetecting = false
    private var placedFailed = false
    private var placedContentRevision = -1
    /// Probe hook: the card view's frame and hidden state as the user sees them.
    var debugCardFrame: CGRect { card.frame }
    var debugCardHidden: Bool { card.isHidden }

    /// - Parameters:
    ///   - controller: What the mouse and the keyboard are told to.
    ///   - locale: The language of the bar and the card.
    ///   - cursorKeeper: What sets the cursor. A test passes one with its own timer.
    ///   - qrActions: What Copy and Open do on the card of a QR code. Open ends the editing, since
    ///     the panel covers the display and the page that opens would be behind it: a test passes
    ///     its own, which opens nothing.
    ///   - qrScheduler: What times the card of a QR code: when it comes, when it goes. A test
    ///     passes a clock that it moves by hand.
    init(
        controller: QuickEditController, locale: Locale = .current,
        cursorKeeper: CursorKeeper = CursorKeeper(),
        qrActions: QRCodeOverlayView.Actions = .system,
        qrScheduler: any Scheduler = MainScheduler()
    ) {
        self.controller = controller
        self.locale = locale
        self.cursorKeeper = cursorKeeper
        let state = controller.state
        canvas = EditorCanvasView(
            shot: controller.shot, state: state, handlesPointer: false, drawsSelection: false)
        canvas.watermarkPicture = controller.region
        bar = QuickEditHostingView(
            rootView: AnyView(
                QuickEditBar(controller: controller)
                    .environment(\.locale, locale)))
        cardRoot = AnyView(
            AttributeLayerContent(
                state: state, appearance: cardAppearance, auto: controller.auto,
                locale: locale
            )
            .environment(\.locale, locale))
        card = QuickEditHostingView(rootView: cardRoot)
        qrOverlay = QRCodeOverlayView(
            scan: controller.qr,
            actions: QRCodeOverlayView.Actions(
                copy: qrActions.copy,
                open: { [weak controller] url in
                    qrActions.open(url)
                    controller?.cancel()
                }),
            locale: locale, scheduler: qrScheduler)
        autoOverlay = AutoMosaicOverlayView(
            auto: controller.auto, dim: AutoMosaicVeilDim(picture: controller.shot.image),
            locale: locale)
        super.init(frame: CGRect(origin: .zero, size: controller.display.frame.size))

        // The picture of the display is at the origin of the display, wherever the canvas puts
        // it in itself.
        let offset = EditorCanvasGeometry.offset(forPicture: state.frame)
        canvas.frame.origin = CGPoint(x: -offset.dx, y: -offset.dy)
        clip.addSubview(canvas)
        addSubview(clip)
        addSubview(sizeLabel)
        handles.frame = bounds
        handles.initialFlowPhase = controller.flowPhase
        addSubview(handles)
        addSubview(autoOverlay)
        addSubview(bar)
        addSubview(grip)
        addSubview(card)
        qrOverlay.frame = bounds
        qrOverlay.place = { [weak controller] rect in controller?.onDisplay(rect) ?? .zero }
        qrOverlay.badgeArea = { [weak controller] in
            controller.map { $0.onDisplay($0.region) } ?? .zero
        }
        qrOverlay.cardArea = { [weak controller] in controller?.visibleArea ?? .zero }
        qrOverlay.obstacles = { [weak self] in self?.controls ?? [] }
        addSubview(qrOverlay)
        controller.dismissCard = { [weak self] in self?.qrOverlay.dismissKeptCard() ?? false }
        controller.isTypingInField = { [weak self] in self?.window?.hasFieldEditorFocus ?? false }
        bar.wantsLayer = true
        card.wantsLayer = true
        Self.lift(bar)
        Self.lift(card)
        card.isHidden = true
        sizeLabel.isHidden = true

        grip.tip = Self.gripName(locale: locale)
        grip.setAccessibilityElement(true)
        grip.setAccessibilityRole(.button)
        grip.setAccessibilityLabel(Self.gripName(locale: locale))
        grip.onMove = { [weak controller] translation in controller?.barDragged(by: translation) }
        grip.onEnd = { [weak controller] in controller?.barDragEnded() }

        bar.onSizeChange = { [weak self] in self?.settle() }
        card.onSizeChange = { [weak self] in self?.settle() }
        bar.onLayout = { [weak self] in self?.hostingDidLayout() }
        card.onLayout = { [weak self] in self?.hostingDidLayout() }
        card.onBeforeLayout = { [weak self] in self?.placeCardBeforeLayout() }
        measure()

        controller.layoutChanged
            .sink { [weak self] in
                MainActor.assumeIsolated { self?.applyLayout() }
            }
            .store(in: &subscriptions)
        // Another tool is a card of another size, in another place.
        state.objectWillChange
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.settleSoon() }
            }
            .store(in: &subscriptions)
        // Detecting / failing changes the card's footer, hence its height, without touching state.
        controller.auto.objectWillChange
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.settleSoon() }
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

    /// Tells the controller how large the bar and the card are, as they are now. A hosting view
    /// takes in what SwiftUI has changed in it when it is laid out, and says how large it should
    /// be only then: it is laid out first. Asked before, it says what it held before the change.
    ///
    /// A hosting view does not tell every change of its size, and the card does not when another
    /// tool is chosen: it is asked, and not waited for. The place and the caret of the card are
    /// worked out from its size, and were wrong for every tool that has another one than the
    /// first.
    private func measure() {
        measuredAttributes = controller.state.attributes
        #if DEBUG
            quickEditLog.info(
                "measure begin attrs=\(String(describing: self.controller.state.attributes), privacy: .public) cardFrame=\(self.card.frame.debugDescription, privacy: .public)"
            )
        #endif
        bar.layoutSubtreeIfNeeded()
        card.layoutSubtreeIfNeeded()
        let barSize = bar.fittingSize
        let cardSize = card.fittingSize
        var isResized = false
        if barSize.width > 0, barSize.height > 0, bar.frame.size != barSize {
            bar.frame.size = barSize
            isResized = true
        }
        if card.frame.size != cardSize {
            card.frame.size = cardSize
            isResized = true
        }
        // Laid out again at the size that it has been given: SwiftUI says where the buttons are
        // by its last layout, and one at another size puts them half a point from where they are.
        if isResized {
            bar.layoutSubtreeIfNeeded()
            card.layoutSubtreeIfNeeded()
        }
        #if DEBUG
            quickEditLog.info(
                "measure end cardFitting=\(cardSize.width, format: .fixed(precision: 1))x\(cardSize.height, format: .fixed(precision: 1))"
            )
        #endif
        if barSize.width > 0, barSize.height > 0 { controller.setBarSize(barSize) }
        controller.setCardSize(cardSize)
    }

    /// Measures the bar and the card and puts the views where the controller says, in the next
    /// turn of the main loop: when the state is about to change, which is when what the card
    /// holds is about to be another, with another size and another place for its caret; and
    /// when a hosting view says that it is another size.
    ///
    /// The card does not wait for the controller's own turn, which is the scheduler's and may
    /// come after the window is shown again: the card of the new tool would be seen for a frame in
    /// the place of the old one, with the caret of the old one. A block that is performed on the
    /// run loop comes in the turn that follows the change, before the loop waits for the next
    /// event, which is when the windows are shown again.
    private func settleSoon() {
        guard !isSettling else { return }
        isSettling = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated { self?.settle() }
        }
    }

    /// A hosting view committed content in its own layout pass: adopt its size and place in the
    /// same pass, so the pass displays the card already at its new frame.
    private func hostingDidLayout() {
        guard !controller.isFinished else { return }
        let barSize = bar.fittingSize
        let cardSize = card.fittingSize
        #if DEBUG
            quickEditLog.info(
                "hostingDidLayout cardFitting=\(cardSize.width, format: .fixed(precision: 1))x\(cardSize.height, format: .fixed(precision: 1)) controllerCardSize=\(self.controller.debugCardSize.width, format: .fixed(precision: 1))x\(self.controller.debugCardSize.height, format: .fixed(precision: 1)) frame=\(self.card.frame.debugDescription, privacy: .public)"
            )
        #endif
        if barSize.width > 0, barSize.height > 0 { controller.setBarSize(barSize) }
        controller.setCardSize(cardSize)
    }

    /// Place the card's new frame before its layout pass lays the new content out. The live card
    /// still holds the previous content until super.layout(), so its fittingSize here is the old
    /// size; a fresh hosting view reads the state as it is now and gives the new one. Without this
    /// the new content is laid centred into the old frame for a displayed frame (the flicker).
    private func placeCardBeforeLayout() {
        guard !controller.isFinished else { return }
        let attrs = controller.state.attributes
        let detecting = controller.auto.isDetecting
        let failed = controller.auto.didFail
        let revision = controller.state.cardContentRevision
        guard
            attrs != placedAttributes || detecting != placedDetecting || failed != placedFailed
                || revision != placedContentRevision
        else { return }
        placedAttributes = attrs
        placedDetecting = detecting
        placedFailed = failed
        placedContentRevision = revision
        let sizer = NSHostingView(rootView: cardRoot)
        sizer.layoutSubtreeIfNeeded()
        let size = sizer.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        measuredAttributes = attrs
        controller.setCardSize(size)
    }

    private func settle() {
        isSettling = false
        guard !controller.isFinished else { return }
        #if DEBUG
            quickEditLog.info("settle")
        #endif
        measure()
        applyLayout()
    }

    /// Puts the views where the controller says. When the card target has changed since the last
    /// measure, measure first: applying a new card with the previous card's height is exactly the
    /// frame that flickers (the edge and the vertical place depend on the height). The editor's
    /// `AttributeLayerController.refresh` measures before placing for the same reason.
    private func applyLayout() {
        #if DEBUG
            quickEditLog.info(
                "apply begin measured=\(String(describing: self.measuredAttributes), privacy: .public) attrs=\(String(describing: self.controller.state.attributes), privacy: .public) cardSize=\(self.controller.debugCardSize.width, format: .fixed(precision: 1))x\(self.controller.debugCardSize.height, format: .fixed(precision: 1))"
            )
        #endif
        if measuredAttributes != controller.state.attributes {
            measure()
        }
        let layout = controller.layout
        clip.show(region: layout.region, of: layout.pictureRegion)
        // The watermark belongs to what will be delivered: the selection. It moves with it.
        if canvas.watermarkPicture != layout.pictureRegion {
            canvas.watermarkPicture = layout.pictureRegion
            canvas.needsDisplay = true
        }
        placeSizeLabel(for: layout)
        handles.show(layout, pictureFrame: controller.pictureFrame, zoom: controller.zoom)
        // The veil covers the selection, not the whole display, and goes with it; while the
        // selection is being changed it is not shown, as the badges are not.
        autoOverlay.frame = layout.region
        autoOverlay.isHidden = layout.isAdjusting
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
            // Not set again to what it is: the card is drawn again for every set.
            if cardAppearance.edge != placement.edge { cardAppearance.edge = placement.edge }
            if cardAppearance.caretX != placement.caretX {
                cardAppearance.caretX = placement.caretX
            }
            #if DEBUG
                quickEditLog.info(
                    "apply card frame=\(placement.frame.debugDescription, privacy: .public) edge=\(String(describing: placement.edge), privacy: .public)"
                )
            #endif
            card.frame = placement.frame
            card.isHidden = false
        } else {
            card.isHidden = true
        }
        applyQRCodes(for: layout)
        onLayout?(layout)
    }

    /// The bar, its handle and the card of the attributes, where they are: what a badge is not
    /// put under.
    private var controls: [CGRect] {
        var frames = [grip, bar, card].filter { !$0.isHidden }.map(\.frame)
        if autoOverlay.isVeilVisible {
            frames.append(autoOverlay.convert(autoOverlay.capsule.bounds, to: self))
        }
        return frames
    }

    /// The badges are shown while the selection is not being changed, which would have them come
    /// and go with every step; they are put again where the codes are now.
    private func applyQRCodes(for layout: QuickEditLayout) {
        qrOverlay.isHidden = layout.isAdjusting
        if layout.isAdjusting { qrOverlay.hover.dismiss() }
        qrOverlay.refresh()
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
        // The label goes with the marks: an annotation that is the active box has the selection
        // show nothing of its own.
        if layout.showsFrameMarks, frame.intersects(region) {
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
        // The card of a QR code is over the bar, and a badge is where the bar is not.
        if !qrOverlay.isHidden, let hit = qrOverlay.hitTest(local) { return hit }
        if !grip.isHidden, grip.frame.contains(local) { return grip }
        if !card.isHidden, card.frame.contains(local) { return card.hitTest(local) ?? card }
        if !bar.isHidden, bar.frame.contains(local) { return bar.hitTest(local) ?? bar }
        // Only the Stop of the capsule takes the mouse; the veil lets it through to the picture.
        if !autoOverlay.isHidden,
            let hit = autoOverlay.hitTest(convert(local, to: autoOverlay))
        {
            return hit
        }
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

    /// Works out the cursor for the place of `event`, or where the pointer was last seen when
    /// there is none, and holds it. Only when it is another than the one shown, unless `forced`:
    /// the system says that it may have changed, as with a cursor update, and it is held again.
    ///
    /// This is the only place that holds the cursor of the panel (ADR-048). A control in the card
    /// that has a cursor of its own does not hold it: it tells the layer what happens to it
    /// (`CursorArbiter`), and the layer has the cursor over it worked out with the rest.
    private func showCursor(for event: NSEvent?, forced: Bool = false) {
        guard !isReleased else { return }
        if let event { lastPointer = convert(event.locationInWindow, from: nil) }
        guard let point = lastPointer else { return }
        let flags = event?.modifierFlags ?? NSEvent.modifierFlags
        let cursor = cursor(at: point, option: flags.contains(.option))
        #if DEBUG
            if cursor != shownCursor {
                log.info(
                    """
                    quick edit cursor: \(String(describing: cursor), privacy: .public) at \
                    (\(Int(point.x)), \(Int(point.y)))
                    """)
            }
        #endif
        guard forced || cursor != shownCursor else { return }
        shownCursor = cursor
        cursorKeeper.hold(cursor.cursor)
    }

    private func cursor(at point: CGPoint, option: Bool) -> EditorCursor {
        if controller.isDraggingBar { return .closedHand }
        // A control that is dragged has the cursor wherever the pointer goes.
        if let claimant = cursorClaimant, claimant.claimsCursorEverywhere,
            let cursor = claimant.claimedCursor
        {
            return cursor
        }
        if !qrOverlay.isHidden, qrOverlay.covers(point) { return .arrow }
        if autoMosaicCovers(point) { return .arrow }
        if !grip.isHidden, grip.frame.contains(point) { return .openHand }
        if !bar.isHidden, bar.frame.contains(point) { return .arrow }
        if !card.isHidden, card.frame.contains(point) { return claimedCursor(at: point) ?? .arrow }
        return controller.cursor(at: point, option: option)
    }

    /// The cursor of the control of the card that is under `point`, when it has one of its own:
    /// the block slider. Where the control is comes from the hit test, as it does for a click, so
    /// the cursor is where the press would go.
    private func claimedCursor(at point: CGPoint) -> EditorCursor? {
        (card.hitTest(point) as? any CursorClaimant)?.claimedCursor
    }

    /// Lets go of the cursor, when the session is over: nothing sets it after this.
    func releaseCursor() {
        isReleased = true
        cursorKeeper.release()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in ownAreas { removeTrackingArea(area) }
        // As the layer of the choosing has them: the moves in any state of the app, and the cursor
        // update in an area of its own, which does not go with `.activeAlways`.
        let moves = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        let updates = NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .activeInActiveApp, .inVisibleRect], owner: self,
            userInfo: nil)
        ownAreas = [moves, updates]
        for area in ownAreas { addTrackingArea(area) }
    }

    // MARK: Events

    override func mouseMoved(with event: NSEvent) {
        let spot = point(of: event)
        // What is under the bar and the card is not what the mouse is on.
        if isOverControls(spot) {
            controller.pointerLeft()
        } else {
            controller.pointerMoved(to: spot)
        }
        showCursor(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        controller.pointerLeft()
        // Out of the layer: where the pointer was last seen is not where it is, and a control
        // that is switched off must not set a cursor for it.
        lastPointer = nil
    }

    /// Whether `point` is on the bar, the handle of the bar, the card, or a badge or the card of a
    /// QR code.
    /// Whether the Stop of the automatic mosaic is under `point`: the veil itself is not a
    /// control, and the mouse goes through it to the picture.
    private func autoMosaicCovers(_ point: CGPoint) -> Bool {
        !autoOverlay.isHidden && autoOverlay.hitTest(convert(point, to: autoOverlay)) != nil
    }

    func isOverControls(_ point: CGPoint) -> Bool {
        autoMosaicCovers(point)
            || (!qrOverlay.isHidden && qrOverlay.covers(point))
            || (!grip.isHidden && grip.frame.contains(point))
            || (!bar.isHidden && bar.frame.contains(point))
            || (!card.isHidden && card.frame.contains(point))
    }

    override func mouseDown(with event: NSEvent) {
        // A press that no button of the bar or of a card took comes up the chain of responders to
        // here, from the view that was hit. It is not a press on the picture that the controls
        // are over: it would draw, carry the selection or pull its edge under the bar, and the bar
        // goes while that is done. The drag and the release that follow are not the picture's
        // either.
        pressIsOnControls = isOverControls(point(of: event))
        if pressIsOnControls { return }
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
        if pressIsOnControls { return }
        controller.pointerDragged(
            to: point(of: event), constrained: event.modifierFlags.contains(.shift),
            centered: event.modifierFlags.contains(.option))
        showCursor(for: event)
    }

    override func mouseUp(with event: NSEvent) {
        if pressIsOnControls {
            pressIsOnControls = false
            return
        }
        controller.pointerUp(
            at: point(of: event), constrained: event.modifierFlags.contains(.shift),
            centered: event.modifierFlags.contains(.option))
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

// MARK: The cursor of the controls of the card

extension QuickEditLayerView: CursorArbiter {
    func cursorMayHaveChanged(for claimant: any CursorClaimant, event: NSEvent?) {
        cursorClaimant = claimant
        showCursor(for: event, forced: true)
    }
}
