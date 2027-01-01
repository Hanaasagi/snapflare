import AppKit
import Combine
import SwiftUI

/// What fills the content of the editor window (F-005): the bar, and the canvas in its scroll view
/// under it, with the two buttons of the crop tool over the canvas (M10.2), what the automatic
/// mosaic shows over it (F-103), the badges of the QR codes of the picture (F-019, M11.3), and the
/// panel of the decoration, which slides out of the right edge of the window over the canvas
/// (M10.3).
///
/// The content reaches up to the top of the window (M10.4, ADR-041): the bar is where the title
/// bar would be, as high as the system made it (`EditorChrome`), with the traffic lights of the
/// window in its left end. It is SwiftUI in a hosting view, as high as that and no higher,
/// whatever it shows. That keeps the canvas where it is when the tool, the selection or the zoom
/// text changes (ADR-018). The scroll view has all of the width and all of the room under the bar;
/// the bar has the whole width. Behind the bar is the view that the window is taken hold of by.
///
/// The attributes are not here: they are in a layer above the bar, out of the window
/// (`AttributeLayerController`), which asks this view where the button of a tool is.
///
/// The panel is not part of the layout. It lies over the canvas, under the bar, and never moves
/// the canvas or its zoom. The handle that brings it out is a lens at the right edge of the
/// window, which comes up when the pointer is there and not before (`EdgeReveal`), and goes down
/// as the panel comes out: the panel is a rectangle, and has no handle at its side. It goes back
/// when the pointer leaves it.
final class EditorContentView: NSView, EdgeRevealTarget, AttributeLayerAnchoring {
    /// The language the overlays speak (F-009, ADR-057).
    private let locale: Locale
    let mainBar: NSHostingView<LanguageRoot<EditorMainBar>>
    /// What is behind the bar: the window is moved and zoomed from the part of the bar that has
    /// no button.
    let barDrag: EditorBarDragView
    let scrollView: EditorScrollView
    /// The panel of the decoration, at the right edge of the window and under the bar. It is out
    /// while `EditorState.isDecorationPanelOpen`, and hidden, past the edge, while it is not.
    let decorationPanel: NSHostingView<LanguageRoot<DecorationPanel>>
    /// The handle at the right edge of the window, under the panel. It is not there with the crop
    /// tool on.
    let edgeHandle: EdgeHandleView
    /// When the handle comes up, and when the panel comes out and goes back.
    let reveal: EdgeReveal
    /// The ✕ and ✓ under what the crop tool has chosen: over the canvas and nothing else, and not
    /// in the way of the mouse except at the buttons and the room between them. Under the veil of
    /// the automatic mosaic.
    let cropOverlay: EditorCropOverlayView
    /// The veil, its capsule and the note: over the canvas and nothing else, and not in the way of
    /// the mouse except at the Stop button.
    let overlay: AutoMosaicOverlayView
    /// The badge on each QR code of the picture while the button of the tool is on, the line round
    /// the code the pointer is on and the card of the code whose badge it is on: over the canvas
    /// and nothing else, and not in the way of the mouse except at a badge and at a card. Over the
    /// veil of the automatic mosaic, which does not dim them, and under the handle and the panel.
    /// The crop tool shows the picture as it is chosen in, and hides them.
    let qrOverlay: QRCodeOverlayView

    private let state: EditorState
    /// Where the buttons of the tools are in the bar, by tool, as the bar last told.
    private let toolFrames: CurrentValueSubject<[EditorTool: CGRect], Never>
    private let smartFrame: CurrentValueSubject<CGRect?, Never>
    /// Where the user picks the picture of a custom background.
    private let imagePicker: any CustomImagePicking
    // PARKED (custom color entry): where the user picked the color of a custom background. See
    // `EditorState.pressCustomBackground`.
    //
    // private let colorPicker: any CustomColorPicking
    private let reduceMotion: () -> Bool
    /// AppKit drives the constraint in a live window. An offscreen host can advance it by hand
    /// when there is no display clock to drive the animator.
    var animatePanelOffset: (NSLayoutConstraint, CGFloat) -> Void = { constraint, destination in
        constraint.animator().constant = destination
    }

    /// How far past the right edge the panel is: all its width while it is away, and none while it
    /// is out. This is what slides.
    private lazy var panelOffset = decorationPanel.trailingAnchor.constraint(
        equalTo: trailingAnchor)
    /// The right side of the handle is the right edge of the window, moved in by the width of the
    /// scroller that is at the edge while that scroller has a column of its own, so that the
    /// handle is never over the thumb of it: `scrollerInset`, which is none for a scroller that
    /// floats over the canvas.
    private lazy var handleTrailing = edgeHandle.trailingAnchor.constraint(
        equalTo: trailingAnchor)
    // PARKED (handle beside the open panel): the right side of the handle was the left edge of the
    // panel, moved in by the scroller's width while the panel was away, and it slid with the panel.
    //
    // private lazy var handleTrailing = edgeHandle.trailingAnchor.constraint(
    //     equalTo: decorationPanel.leadingAnchor)
    private let scheduler: any Scheduler
    /// Whether the panel is out, as of the last time it was told to come or go. The state tells
    /// before it changes, so this is what is true while the panel slides.
    private var isPanelOut: Bool
    /// What hides the panel when it is all the way back; there is none while it is out or on its
    /// way out.
    private var hiding: ScheduledWork?
    private var subscriptions: Set<AnyCancellable> = []
    private var windowSubscriptions: [AnyCancellable] = []
    private var trackingArea: NSTrackingArea?

    /// - Parameters:
    ///   - auto: The automatic mosaic of the editor, whose button is on the bar.
    ///   - qr: The QR codes of the picture, whose button is on the bar and whose badges are over
    ///     the canvas. A window that was not told of any has none.
    ///   - chrome: How high the bar is, and how much room the traffic lights have in it.
    ///   - onSave: The Save button of the bar.
    ///   - onCopy: The Copy button of the bar.
    ///   - imagePicker: Where the user picks the picture of a custom background: the open panel
    ///     of the system, or a stand-in in a test.
    ///   - scheduler: What the delays of the handle's and the panel's coming and going, and of the
    ///     QR cards', are told by.
    ///   - reduceMotion: Whether the user asked the system for less motion, which the panel
    ///     answers by not sliding.
    @MainActor
    init(
        shot: Shot, state: EditorState, auto: AutoMosaic, qr: QRCodeScan = QRCodeScan(),
        chrome: EditorChrome = .standard, locale: Locale = .current,
        onSave: @escaping () -> Void, onCopy: @escaping () -> Void,
        imagePicker: any CustomImagePicking = SystemImagePicker(),
        scheduler: any Scheduler = MainScheduler(),
        reduceMotion: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        self.state = state
        self.locale = locale
        self.imagePicker = imagePicker
        self.scheduler = scheduler
        self.reduceMotion = reduceMotion
        isPanelOut = state.isDecorationPanelOpen
        let reveal = EdgeReveal(scheduler: scheduler)
        self.reveal = reveal
        let toolFrames = CurrentValueSubject<[EditorTool: CGRect], Never>([:])
        self.toolFrames = toolFrames
        let smartFrame = CurrentValueSubject<CGRect?, Never>(nil)
        self.smartFrame = smartFrame
        mainBar = NSHostingView(
            rootView: LanguageRoot {
                EditorMainBar(
                    state: state, auto: auto, qr: qr, chrome: chrome, onSave: onSave,
                    onCopy: onCopy,
                    onToolFrames: { toolFrames.send($0) },
                    onSmartFrame: { smartFrame.send($0) })
            })
        // The bar is under the title bar of the window, which would make it a safe area that the
        // bar keeps its buttons out of: the top of every button would not be one (probe).
        mainBar.safeAreaRegions = []
        barDrag = EditorBarDragView()
        // The panel has the size it is given, and does not ask the window for any.
        // The open panel is a sheet of the window the panel is in, and starts in the folder that
        // the last picture was chosen from; the state reads the file that is chosen, keeps the
        // folder for the next time, and makes the picture the background. The closure is set on
        // the panel before it is wrapped, so the wrapper keeps holding the configured panel.
        var decoration = DecorationPanel(state: state)
        let panel = NSHostingView(rootView: LanguageRoot { decoration })
        decoration.pickCustomImage = { [weak panel] in
            imagePicker.show(startingIn: state.customImageFolder, over: panel?.window) {
                state.chooseCustomImage(at: $0)
            }
        }
        panel.rootView = LanguageRoot { decoration }
        // PARKED (custom color entry): what the swatch did when it asked for a color. The color
        // panel started from the color the user chose last, and every color that was picked there
        // was the background, as it was picked.
        //
        // let panel = NSHostingView(
        //     rootView: DecorationPanel(
        //         state: state,
        //         pickCustomColor: {
        //             colorPicker.show(color: state.decorationStyle.customColor ?? .standard) {
        //                 state.setDecorationBackground(.custom($0))
        //             }
        //         }))
        panel.sizingOptions = []
        decorationPanel = panel
        let handle = EdgeHandleView(locale: locale)
        handle.onPress = { reveal.handleClicked() }
        edgeHandle = handle
        // How much the veil dims the picture is what the picture calls for, taken once, here.
        let overlay = AutoMosaicOverlayView(
            auto: auto, dim: AutoMosaicVeilDim(picture: shot.image), locale: locale)
        self.overlay = overlay
        let cropOverlay = EditorCropOverlayView(state: state, locale: locale)
        self.cropOverlay = cropOverlay
        let qrOverlay = QRCodeOverlayView(scan: qr, locale: locale, scheduler: scheduler)
        self.qrOverlay = qrOverlay
        // The canvas sets the pointer over its whole area, also under the capsule of the overlay,
        // the buttons of the crop, the badges and the card of the QR codes, the panel and the
        // handle, so it asks them where they are: there the pointer is the arrow.
        scrollView = EditorScrollView(
            canvas: EditorCanvasView(
                shot: shot, state: state,
                isCovered: {
                    overlay.capsuleCovers(windowPoint: $0) || cropOverlay.covers(windowPoint: $0)
                        || qrOverlay.covers(windowPoint: $0)
                        || Self.covers(panel, windowPoint: $0) || handle.covers(windowPoint: $0)
                }),
            state: state)
        super.init(frame: .zero)

        // The handle and the panel are over everything else, and the panel over the handle: a
        // handle that is going down as the panel comes out is covered by it.
        //
        // PARKED (handle beside the open panel): the handle was the last, over the panel, as it
        // stood at its side: `[…, overlay, panel, handle]`.
        for subview in [
            barDrag, mainBar, scrollView, cropOverlay, overlay, qrOverlay, handle, panel,
        ] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        NSLayoutConstraint.activate([
            mainBar.topAnchor.constraint(equalTo: topAnchor),
            mainBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            mainBar.heightAnchor.constraint(equalToConstant: chrome.barHeight),
            barDrag.topAnchor.constraint(equalTo: mainBar.topAnchor),
            barDrag.leadingAnchor.constraint(equalTo: mainBar.leadingAnchor),
            barDrag.trailingAnchor.constraint(equalTo: mainBar.trailingAnchor),
            barDrag.bottomAnchor.constraint(equalTo: mainBar.bottomAnchor),
            scrollView.topAnchor.constraint(equalTo: mainBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.topAnchor.constraint(equalTo: mainBar.bottomAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.widthAnchor.constraint(equalToConstant: EditorGeometry.decorationPanelWidth),
            panelOffset,
            handle.topAnchor.constraint(equalTo: panel.topAnchor),
            handle.bottomAnchor.constraint(equalTo: panel.bottomAnchor),
            handle.widthAnchor.constraint(equalToConstant: EdgeHandleGeometry.depth),
            handleTrailing,
            cropOverlay.topAnchor.constraint(equalTo: scrollView.topAnchor),
            cropOverlay.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            cropOverlay.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            cropOverlay.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            overlay.topAnchor.constraint(equalTo: scrollView.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            qrOverlay.topAnchor.constraint(equalTo: scrollView.topAnchor),
            qrOverlay.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            qrOverlay.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            qrOverlay.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
        ])
        // The buttons are put by the part of the canvas that can be seen.
        cropOverlay.follow(scrollView)
        // So are the badges, by where the codes are on the canvas, and by what of it can be seen.
        qrOverlay.place = { [weak self] rect in
            guard let self, let canvas = scrollView.documentView else { return .zero }
            let onCanvas = EditorCanvasGeometry.canvasRect(
                forImageRect: rect, picture: state.frame)
            return qrOverlay.convert(onCanvas, from: canvas)
        }
        qrOverlay.badgeArea = { [weak self] in
            guard let self else { return .zero }
            return qrOverlay.convert(scrollView.contentView.frame, from: scrollView)
        }
        qrOverlay.cardArea = { [weak self] in self?.qrCardArea() ?? .zero }
        qrOverlay.follow(scrollView)

        reveal.target = self
        place(panelOut: isPanelOut)
        edgeHandle.isPanelOut = isPanelOut
        toolChanged(to: state.tool)
        syncHandle()

        // `@Published` tells before the change: the new value is what comes with it.
        state.$isDecorationPanelOpen.dropFirst().removeDuplicates().sink { [weak self] open in
            self?.slide(open: open)
        }
        .store(in: &subscriptions)
        state.$tool.dropFirst().removeDuplicates().sink { [weak self] tool in
            self?.toolChanged(to: tool)
        }
        .store(in: &subscriptions)
        // The codes that count are those in what is kept: `@Published` tells before the change,
        // with the new value. What is on the canvas goes by the state in every other way too (the
        // crop, the decoration, the zoom), and is put again when the state has changed.
        state.$crop.removeDuplicates().sink { [weak qr] crop in qr?.setRegion(crop) }
            .store(in: &subscriptions)
        state.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.qrOverlay.refresh() }
        }
        .store(in: &subscriptions)
        // A scroller that comes or goes at the right edge, or turns from one kind to the other,
        // moves the handle out of its way or back. The scroll view takes the new kind from the
        // same notification that is told here, and not before it, so the clip view is watched as
        // well: its frame is what changes when the scroller takes room or gives it back. The
        // first value of the scroller comes with its subscription, and puts the handle where it
        // belongs for the window that is made.
        if let scroller = scrollView.verticalScroller {
            scroller.publisher(for: \.isHidden).removeDuplicates().sink { [weak self] _ in
                MainActor.assumeIsolated { self?.scrollerChanged() }
            }
            .store(in: &subscriptions)
        }
        NotificationCenter.default.publisher(
            for: NSScroller.preferredScrollerStyleDidChangeNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollerChanged() }
        }
        .store(in: &subscriptions)
        NotificationCenter.default.publisher(
            for: NSView.frameDidChangeNotification, object: scrollView.contentView
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollerChanged() }
        }
        .store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: The layer of the attributes

    /// Where the button of `tool` is on the screen, nil before the bar has been laid out and when
    /// the view is not in a window. The bar tells where the buttons are in its own space, with the
    /// origin at the top left, whichever way its view is turned.
    func frameOnScreen(of tool: EditorTool) -> CGRect? {
        guard let window, let frame = toolFrames.value[tool] else { return nil }
        let local = Self.local(
            frame, barHeight: mainBar.bounds.height, isFlipped: mainBar.isFlipped)
        return window.convertToScreen(mainBar.convert(local, to: nil))
    }

    /// A frame that the bar told of, with the origin at the top left of the bar, in the
    /// coordinates of its view, whichever way that is turned.
    static func local(_ frame: CGRect, barHeight: CGFloat, isFlipped: Bool) -> CGRect {
        isFlipped
            ? frame
            : CGRect(
                x: frame.minX, y: barHeight - frame.maxY, width: frame.width,
                height: frame.height)
    }

    var toolFramesChanged: AnyPublisher<Void, Never> {
        Publishers.Merge(
            toolFrames.dropFirst().removeDuplicates().map { _ in },
            smartFrame.dropFirst().removeDuplicates().map { _ in }
        ).eraseToAnyPublisher()
    }

    func smartButtonFrameOnScreen() -> CGRect? {
        guard let window, let frame = smartFrame.value else { return nil }
        let local = Self.local(
            frame, barHeight: mainBar.bounds.height, isFlipped: mainBar.isFlipped)
        return window.convertToScreen(mainBar.convert(local, to: nil))
    }

    // MARK: The QR codes

    /// Where a card is kept, in the points of the overlay of the codes: in what can be seen of the
    /// canvas, and not under the panel while that is out.
    private func qrCardArea() -> CGRect {
        var area = qrOverlay.convert(scrollView.contentView.frame, from: scrollView)
        if isPanelOut {
            let panel = qrOverlay.convert(restingPanelFrame, from: self)
            area.size.width = max(0, min(area.maxX, panel.minX) - area.minX)
        }
        return area
    }

    // MARK: The panel

    /// Whether `windowPoint` is on `view`, which is not there when it is hidden.
    private static func covers(_ view: NSView, windowPoint: CGPoint) -> Bool {
        !view.isHidden && view.bounds.contains(view.convert(windowPoint, from: nil))
    }

    /// Puts the panel where it is out or away, with no sliding.
    private func place(panelOut: Bool) {
        panelOffset.constant = panelOut ? 0 : EditorGeometry.decorationPanelWidth
        decorationPanel.isHidden = !panelOut
        // PARKED (handle beside the open panel): the handle was placed with the panel, at its
        // side while it was out: `handleTrailing.constant = handleOffset(panelOut: panelOut)`,
        // where `handleOffset(panelOut:)` was `panelOut ? 0 : -scrollerInset`.
    }

    /// Puts the handle at the right edge of the window, in from it by the room of the scroller.
    private func placeHandle() {
        let constant = -scrollerInset
        guard handleTrailing.constant != constant else { return }
        handleTrailing.constant = constant
        needsLayout = true
    }

    /// How long the panel takes to come out of the edge, and to go back into it.
    static let slideOutDuration: TimeInterval = 0.22
    static let slideBackDuration: TimeInterval = 0.18

    /// Slides the panel out of the edge, or back into it; with no window to show it, or when the
    /// system is asked for less motion, it is there or gone at once. The handle does not go with
    /// it: it is down while the panel is out, and stays at the edge, under it.
    private func slide(open: Bool) {
        // A panel that was on its way back and is called out again is not to be hidden.
        hiding?.cancel()
        hiding = nil
        isPanelOut = open
        if open {
            decorationPanel.isHidden = false
        } else {
            reveal.panelDidClose()
            if let window, let responder = window.firstResponder as? NSView,
                responder.isDescendant(of: decorationPanel)
            {
                // What is typed in a field of the panel is taken before the panel goes.
                window.makeFirstResponder(nil)
            }
        }
        edgeHandle.isPanelOut = open
        syncHandle()
        guard window != nil, !reduceMotion() else {
            place(panelOut: open)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = open ? Self.slideOutDuration : Self.slideBackDuration
            context.timingFunction = CAMediaTimingFunction(name: open ? .easeOut : .easeIn)
            context.allowsImplicitAnimation = true
            animatePanelOffset(panelOffset, open ? 0 : EditorGeometry.decorationPanelWidth)
            // PARKED (handle beside the open panel): the handle slid with the panel:
            // `handleTrailing.animator().constant = handleOffset(panelOut: open)`.
        }
        guard !open else { return }
        // The panel is hidden when it is all the way back, so that it is not in the way of the
        // mouse or of VoiceOver; the clock is the scheduler's and not the animation's end, which
        // tells it on a later turn of the main thread.
        hiding = scheduler.schedule(after: Self.slideBackDuration) { [weak self] in
            self?.hiding = nil
            self?.decorationPanel.isHidden = true
        }
    }

    /// The handle is up while the pointer has brought it up, and is down while the panel is out:
    /// it has done what it is for, and the panel is a rectangle with no handle at its side.
    private func syncHandle() {
        edgeHandle.isShown = reveal.isHandleRaised && !isPanelOut
        if !edgeHandle.isShown { edgeHandle.isHovered = false }
        // PARKED (handle beside the open panel): the handle stayed up on the left of the panel
        // while it was out, turned round: `edgeHandle.isShown = reveal.isHandleRaised || isPanelOut`.
    }

    /// The crop tool shows the picture and not its decoration, and has no panel and no handle.
    private func toolChanged(to tool: EditorTool) {
        edgeHandle.isHidden = tool == .crop
        reveal.isAvailable = tool != .crop
        // The badges are not over what the crop tool chooses in, and a card that was kept goes.
        qrOverlay.isHidden = tool == .crop
        if tool == .crop { qrOverlay.hover.dismiss() }
    }

    // MARK: The scroller

    /// How much room the vertical scroller of the canvas takes at the right edge, where the
    /// handle is: its width while there is one, because the canvas is larger than the window and
    /// has something to scroll, and it is a legacy scroller, which has a column of its own that
    /// the canvas does not reach. A scroller that floats over the canvas, which is what the
    /// system has when there is a trackpad, takes no room at all: the canvas goes to the edge of
    /// the window, and so does the handle.
    var scrollerInset: CGFloat {
        guard scrollView.hasVerticalScroller, scrollView.scrollerStyle == .legacy,
            let scroller = scrollView.verticalScroller, !scroller.isHidden
        else { return 0 }
        return NSScroller.scrollerWidth(for: scroller.controlSize, scrollerStyle: .legacy)
    }

    /// A scroller came or went, or turned from one kind into the other, and the room it takes is
    /// another: the handle steps aside or back. Also with the panel out, so that the handle is
    /// where it should be when the panel goes back.
    private func scrollerChanged() {
        placeHandle()
    }

    // MARK: EdgeRevealTarget

    var isPanelShown: Bool { isPanelOut }

    var canShowPanel: Bool { state.canShowDecorationPanel }

    var isPanelHeld: Bool {
        // The open panel is on the screen: a picture is being chosen for the panel, and the panel
        // that went away would leave the user choosing for nothing.
        if imagePicker.isShowing { return true }
        // PARKED (custom color entry): the same for the color panel.
        //
        // if colorPicker.isShowing { return true }
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: decorationPanel)
    }

    func setHandle(raised: Bool) {
        syncHandle()
    }

    func setPanel(shown: Bool) {
        state.setDecorationPanel(open: shown)
    }

    // MARK: The pointer

    /// The part of the window that the canvas has, and the panel and the handle as well: they
    /// are as high as it is.
    private var edgeRegion: CGRect { scrollView.frame }

    /// Where the panel is when it is out, wherever it is now.
    private var restingPanelFrame: CGRect {
        CGRect(
            x: bounds.maxX - EditorGeometry.decorationPanelWidth, y: edgeRegion.minY,
            width: EditorGeometry.decorationPanelWidth, height: edgeRegion.height)
    }

    /// The lens of the handle where it rests: at the right edge of the window, left of the
    /// scroller when that has a column of its own. The lens that is drawn while the handle comes
    /// up is not what the pointer is measured by: that way a pointer that is still does not come
    /// on and off the handle as it grows.
    ///
    /// PARKED (handle beside the open panel): with the panel out the lens was on the left of the
    /// panel, `right = bounds.maxX - EditorGeometry.decorationPanelWidth`, and this was
    /// `restingHandle(panelOut:)`.
    private var restingHandle: EdgeHandleGeometry {
        EdgeHandleGeometry(
            frame: CGRect(
                x: bounds.maxX - scrollerInset - EdgeHandleGeometry.depth, y: edgeRegion.minY,
                width: EdgeHandleGeometry.depth, height: edgeRegion.height))
    }

    /// The strip along the right edge, left of the scroller when that has a column of its own,
    /// where the pointer brings the handle up. It reaches a point past the edge, so that the edge
    /// itself is in it.
    private var triggerStrip: CGRect {
        CGRect(
            x: bounds.maxX - scrollerInset - EdgeHandleGeometry.triggerWidth, y: edgeRegion.minY,
            width: EdgeHandleGeometry.triggerWidth + 1, height: edgeRegion.height)
    }

    /// Where `point`, in this view, is as far as the handle and the panel go.
    func zone(at point: CGPoint) -> EdgeReveal.Zone {
        guard reveal.isAvailable else { return .away }
        if isPanelOut {
            // The panel is a rectangle, and the handle is down under it: what is not the panel
            // is away.
            //
            // PARKED (handle beside the open panel): the lens on the left of the panel was the
            // handle's, whatever was brought up: `restingHandle(panelOut: true).contains(point)
            // ? .handle : .away`.
            return restingPanelFrame.contains(point) ? .panel : .away
        }
        if reveal.isHandleRaised, restingHandle.contains(point) { return .handle }
        return triggerStrip.contains(point) ? .edge : .away
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let zone = zone(at: convert(event.locationInWindow, from: nil))
        edgeHandle.isHovered = zone == .handle
        reveal.pointerMoved(to: zone)
    }

    override func mouseExited(with event: NSEvent) {
        edgeHandle.isHovered = false
        reveal.pointerMoved(to: .away)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
            windowSubscriptions = []
            return
        }
        // A window that is no longer the one in front gets no more moves of the mouse: the
        // pointer is as good as away.
        let resigned = NotificationCenter.default.publisher(
            for: NSWindow.didResignKeyNotification, object: window
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.edgeHandle.isHovered = false
                self?.reveal.pointerMoved(to: .away)
            }
        }
        // A window that is closed lets go of the open panel that is on it.
        // PARKED (custom color entry): it let go of the color panel too, which the next window
        // may want: `self?.colorPicker.dismiss()`.
        let closing = NotificationCenter.default.publisher(
            for: NSWindow.willCloseNotification, object: window
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.imagePicker.dismiss() }
        }
        windowSubscriptions = [resigned, closing]
    }
}
