import AppKit
import Combine
import SwiftUI

/// What fills the content of the editor window (F-005): the main bar, the attribute bar, and the
/// canvas in its scroll view, with the two buttons of the crop tool over the canvas (M10.2), what
/// the automatic mosaic shows over it (F-103), and the panel of the decoration, which slides out
/// of the right edge of the window over the canvas (M10.3).
///
/// The two bars are SwiftUI in a hosting view, as high as `EditorGeometry` says and no higher,
/// whatever they show. That keeps the canvas where it is when the tool, the selection or the
/// zoom text changes (ADR-018). The scroll view has all of the width and all of the room under
/// the bars; the bars have the whole width.
///
/// The panel is not part of the layout. It lies over the canvas, under the bars, and never moves
/// the canvas or its zoom. The handle that brings it out is a curve on its left edge: at the
/// right edge of the window while the panel is away, where it comes up when the pointer is there
/// and not before (`EdgeReveal`), and it goes with the panel as it comes out.
final class EditorContentView: NSView, EdgeRevealTarget {
    let mainBar: NSHostingView<EditorMainBar>
    let attributeBar: NSHostingView<EditorAttributeBar>
    let scrollView: EditorScrollView
    /// The panel of the decoration, at the right edge of the window and under the bars. It is out
    /// while `EditorState.isDecorationPanelOpen`, and hidden, past the edge, while it is not.
    let decorationPanel: NSHostingView<DecorationPanel>
    /// The handle on the left edge of the panel. It is not there with the crop tool on.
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

    private let state: EditorState
    /// Where the user picks the picture of a custom background.
    private let imagePicker: any CustomImagePicking
    // PARKED (custom color entry): where the user picked the color of a custom background. See
    // `EditorState.pressCustomBackground`.
    //
    // private let colorPicker: any CustomColorPicking
    private let reduceMotion: () -> Bool
    /// How far past the right edge the panel is: all its width while it is away, and none while it
    /// is out. This is what slides.
    private lazy var panelOffset = decorationPanel.trailingAnchor.constraint(
        equalTo: trailingAnchor)
    /// The right side of the handle is the left edge of the panel: with the panel out, that is
    /// where it stands; with the panel away, it is moved in by the width of the scroller that is
    /// at the edge, so that the handle is never over the thumb of it. This slides with the panel.
    private lazy var handleTrailing = edgeHandle.trailingAnchor.constraint(
        equalTo: decorationPanel.leadingAnchor)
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
    ///   - auto: The automatic mosaic of the editor, whose button is on the main bar.
    ///   - onSave: The Save button of the main bar.
    ///   - onCopy: The Copy button of the main bar.
    ///   - imagePicker: Where the user picks the picture of a custom background: the open panel
    ///     of the system, or a stand-in in a test.
    ///   - scheduler: What the delays of the handle's and the panel's coming and going are told by.
    ///   - reduceMotion: Whether the user asked the system for less motion, which the panel
    ///     answers by not sliding.
    @MainActor
    init(
        shot: Shot, state: EditorState, auto: AutoMosaic, onSave: @escaping () -> Void,
        onCopy: @escaping () -> Void, imagePicker: any CustomImagePicking = SystemImagePicker(),
        scheduler: any Scheduler = MainScheduler(),
        reduceMotion: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        self.state = state
        self.imagePicker = imagePicker
        self.scheduler = scheduler
        self.reduceMotion = reduceMotion
        isPanelOut = state.isDecorationPanelOpen
        let reveal = EdgeReveal(scheduler: scheduler)
        self.reveal = reveal
        mainBar = NSHostingView(
            rootView: EditorMainBar(state: state, auto: auto, onSave: onSave, onCopy: onCopy))
        attributeBar = NSHostingView(rootView: EditorAttributeBar(state: state))
        // The panel has the size it is given, and does not ask the window for any.
        let panel = NSHostingView(rootView: DecorationPanel(state: state))
        // The open panel is a sheet of the window the panel is in, and starts in the folder that
        // the last picture was chosen from; the state reads the file that is chosen, keeps the
        // folder for the next time, and makes the picture the background.
        panel.rootView.pickCustomImage = { [weak panel] in
            imagePicker.show(startingIn: state.customImageFolder, over: panel?.window) {
                state.chooseCustomImage(at: $0)
            }
        }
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
        let handle = EdgeHandleView()
        handle.onPress = { reveal.handleClicked() }
        edgeHandle = handle
        // How much the veil dims the picture is what the picture calls for, taken once, here.
        let overlay = AutoMosaicOverlayView(
            auto: auto, dim: AutoMosaicVeilDim(picture: shot.image))
        self.overlay = overlay
        let cropOverlay = EditorCropOverlayView(state: state)
        self.cropOverlay = cropOverlay
        // The canvas sets the pointer over its whole area, also under the capsule of the overlay,
        // the buttons of the crop and the panel with its handle, so it asks them where they are:
        // there the pointer is the arrow.
        scrollView = EditorScrollView(
            canvas: EditorCanvasView(
                shot: shot, state: state,
                isCovered: {
                    overlay.capsuleCovers(windowPoint: $0) || cropOverlay.covers(windowPoint: $0)
                        || Self.covers(panel, windowPoint: $0) || handle.covers(windowPoint: $0)
                }),
            state: state)
        super.init(frame: .zero)

        // The panel and its handle are over everything else.
        for subview in [mainBar, attributeBar, scrollView, cropOverlay, overlay, panel, handle] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        NSLayoutConstraint.activate([
            mainBar.topAnchor.constraint(equalTo: topAnchor),
            mainBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            mainBar.heightAnchor.constraint(equalToConstant: EditorGeometry.mainBarHeight),
            attributeBar.topAnchor.constraint(equalTo: mainBar.bottomAnchor),
            attributeBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            attributeBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            attributeBar.heightAnchor.constraint(
                equalToConstant: EditorGeometry.attributeBarHeight),
            scrollView.topAnchor.constraint(equalTo: attributeBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.topAnchor.constraint(equalTo: attributeBar.bottomAnchor),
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
        ])
        // The buttons are put by the part of the canvas that can be seen.
        cropOverlay.follow(scrollView)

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
        // A scroller that comes or goes at the right edge moves the handle out of its way.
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
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: The panel

    /// Whether `windowPoint` is on `view`, which is not there when it is hidden.
    private static func covers(_ view: NSView, windowPoint: CGPoint) -> Bool {
        !view.isHidden && view.bounds.contains(view.convert(windowPoint, from: nil))
    }

    /// Puts the panel where it is out or away, with no sliding.
    private func place(panelOut: Bool) {
        panelOffset.constant = panelOut ? 0 : EditorGeometry.decorationPanelWidth
        handleTrailing.constant = handleOffset(panelOut: panelOut)
        decorationPanel.isHidden = !panelOut
    }

    /// How far the right side of the handle is from the left edge of the panel: none with the
    /// panel out, and, with the panel away, the width of the scroller, to the left.
    private func handleOffset(panelOut: Bool) -> CGFloat {
        panelOut ? 0 : -scrollerInset
    }

    /// How long the panel takes to come out of the edge, and to go back into it.
    static let slideOutDuration: TimeInterval = 0.22
    static let slideBackDuration: TimeInterval = 0.18

    /// Slides the panel out of the edge, or back into it, and the handle with it; with no window
    /// to show it, or when the system is asked for less motion, they are there or gone at once.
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
            panelOffset.animator().constant = open ? 0 : EditorGeometry.decorationPanelWidth
            handleTrailing.animator().constant = handleOffset(panelOut: open)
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

    /// The handle is up while the pointer has brought it up, and while the panel is out.
    private func syncHandle() {
        edgeHandle.isShown = reveal.isHandleRaised || isPanelOut
        if !edgeHandle.isShown { edgeHandle.isHovered = false }
    }

    /// The crop tool shows the picture and not its decoration, and has no panel and no handle.
    private func toolChanged(to tool: EditorTool) {
        edgeHandle.isHidden = tool == .crop
        reveal.isAvailable = tool != .crop
    }

    // MARK: The scroller

    /// How wide the vertical scroller of the canvas is while there is one: the canvas is larger
    /// than the window, and has something to scroll. It is at the right edge, where the handle is.
    var scrollerInset: CGFloat {
        guard scrollView.hasVerticalScroller, let scroller = scrollView.verticalScroller,
            !scroller.isHidden
        else { return 0 }
        return NSScroller.scrollerWidth(
            for: scroller.controlSize, scrollerStyle: scrollView.scrollerStyle)
    }

    /// A scroller came or went, or changed its width: a handle at the edge steps aside or back.
    private func scrollerChanged() {
        guard !isPanelOut else { return }
        handleTrailing.constant = handleOffset(panelOut: false)
        needsLayout = true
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

    /// The lens of the handle where it rests: on the left of the panel while the panel is out, and
    /// at the right edge, left of the scroller, while it is away. The lens that is drawn while the
    /// panel slides is somewhere between, and it is not what the pointer is measured by: that way
    /// a pointer that is still does not come on and off the handle as it goes by.
    private func restingHandle(panelOut: Bool) -> EdgeHandleGeometry {
        let right =
            panelOut
            ? bounds.maxX - EditorGeometry.decorationPanelWidth : bounds.maxX - scrollerInset
        return EdgeHandleGeometry(
            frame: CGRect(
                x: right - EdgeHandleGeometry.depth, y: edgeRegion.minY,
                width: EdgeHandleGeometry.depth, height: edgeRegion.height))
    }

    /// The strip along the right edge, left of the scroller, where the pointer brings the handle
    /// up. It reaches a point past the edge, so that the edge itself is in it.
    private var triggerStrip: CGRect {
        CGRect(
            x: bounds.maxX - scrollerInset - EdgeHandleGeometry.triggerWidth, y: edgeRegion.minY,
            width: EdgeHandleGeometry.triggerWidth + 1, height: edgeRegion.height)
    }

    /// Where `point`, in this view, is as far as the handle and the panel go.
    func zone(at point: CGPoint) -> EdgeReveal.Zone {
        guard reveal.isAvailable else { return .away }
        if isPanelOut {
            if restingPanelFrame.contains(point) { return .panel }
            return restingHandle(panelOut: true).contains(point) ? .handle : .away
        }
        if reveal.isHandleRaised, restingHandle(panelOut: false).contains(point) {
            return .handle
        }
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
