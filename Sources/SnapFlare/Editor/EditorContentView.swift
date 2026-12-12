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
/// zoom text changes (ADR-018). The scroll view has what is left: all of the width, or what the
/// panel leaves it while the user keeps the panel out. The bars keep their width either way.
///
/// The panel is not part of the layout. It lies over the canvas, under the bars, and its tab sits
/// on its left edge: at the right edge of the window while the panel is away, so the pointer
/// brings the panel out (`EdgeReveal`) without the canvas moving. Only a panel that is kept
/// takes its column from the canvas, which fits the picture to what is left.
final class EditorContentView: NSView, EdgeRevealTarget {
    let mainBar: NSHostingView<EditorMainBar>
    let attributeBar: NSHostingView<EditorAttributeBar>
    let scrollView: EditorScrollView
    /// The panel of the decoration, at the right edge of the window and under the bars. It is out
    /// while `EditorState.isDecorationPanelOpen`, and hidden, past the edge, while it is not.
    let decorationPanel: NSHostingView<DecorationPanel>
    /// The tab on its left edge. It is not there with the crop tool on.
    let decorationTab: NSHostingView<DecorationTab>
    /// When the panel comes out and goes back.
    let reveal: EdgeReveal
    /// The ✕ and ✓ under what the crop tool has chosen: over the canvas and nothing else, and not
    /// in the way of the mouse except at the buttons and the room between them. Under the veil of
    /// the automatic mosaic.
    let cropOverlay: EditorCropOverlayView
    /// The veil, its capsule and the note: over the canvas and nothing else, and not in the way of
    /// the mouse except at the Stop button.
    let overlay: AutoMosaicOverlayView

    private let state: EditorState
    private let reduceMotion: () -> Bool
    /// The canvas ends at the edge of the window, or where the panel that is kept begins: one of
    /// the two is on.
    private lazy var scrollToEdge = scrollView.trailingAnchor.constraint(equalTo: trailingAnchor)
    private lazy var scrollToPanel = scrollView.trailingAnchor.constraint(
        equalTo: trailingAnchor, constant: -EditorGeometry.decorationPanelWidth)
    /// How far past the right edge the panel is: all its width while it is away, and none while it
    /// is out. This is what slides.
    private lazy var panelOffset = decorationPanel.trailingAnchor.constraint(
        equalTo: trailingAnchor)
    private let scheduler: any Scheduler
    /// What hides the panel when it is all the way back; there is none while it is out or on its
    /// way out.
    private var hiding: ScheduledWork?
    private var subscriptions: Set<AnyCancellable> = []
    private var windowSubscription: AnyCancellable?
    private var trackingArea: NSTrackingArea?

    /// - Parameters:
    ///   - auto: The automatic mosaic of the editor, whose button is on the main bar.
    ///   - onSave: The Save button of the main bar.
    ///   - onCopy: The Copy button of the main bar.
    ///   - scheduler: What the delays of the panel's coming and going are told by.
    ///   - reduceMotion: Whether the user asked the system for less motion, which the panel
    ///     answers by not sliding.
    @MainActor
    init(
        shot: Shot, state: EditorState, auto: AutoMosaic, onSave: @escaping () -> Void,
        onCopy: @escaping () -> Void, scheduler: any Scheduler = MainScheduler(),
        reduceMotion: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        self.state = state
        self.scheduler = scheduler
        self.reduceMotion = reduceMotion
        let reveal = EdgeReveal(scheduler: scheduler)
        self.reveal = reveal
        mainBar = NSHostingView(
            rootView: EditorMainBar(state: state, auto: auto, onSave: onSave, onCopy: onCopy))
        attributeBar = NSHostingView(rootView: EditorAttributeBar(state: state))
        // The panel and its tab have the size they are given, and do not ask the window for any.
        let panel = NSHostingView(rootView: DecorationPanel(state: state))
        panel.sizingOptions = []
        decorationPanel = panel
        let tab = NSHostingView(
            rootView: DecorationTab(
                state: state, isKept: false, onPress: { reveal.tabClicked() }))
        tab.sizingOptions = []
        decorationTab = tab
        // How much the veil dims the picture is what the picture calls for, taken once, here.
        let overlay = AutoMosaicOverlayView(
            auto: auto, dim: AutoMosaicVeilDim(picture: shot.image))
        self.overlay = overlay
        let cropOverlay = EditorCropOverlayView(state: state)
        self.cropOverlay = cropOverlay
        // The canvas sets the pointer over its whole area, also under the capsule of the overlay,
        // the buttons of the crop and the panel with its tab, so it asks them where they are:
        // there the pointer is the arrow.
        scrollView = EditorScrollView(
            canvas: EditorCanvasView(
                shot: shot, state: state,
                isCovered: {
                    overlay.capsuleCovers(windowPoint: $0) || cropOverlay.covers(windowPoint: $0)
                        || Self.covers(panel, windowPoint: $0) || Self.covers(tab, windowPoint: $0)
                }),
            state: state)
        super.init(frame: .zero)

        // The panel and its tab are over everything else.
        for subview in [mainBar, attributeBar, scrollView, cropOverlay, overlay, panel, tab] {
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
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.topAnchor.constraint(equalTo: attributeBar.bottomAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.widthAnchor.constraint(equalToConstant: EditorGeometry.decorationPanelWidth),
            panelOffset,
            tab.trailingAnchor.constraint(equalTo: panel.leadingAnchor),
            tab.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            tab.widthAnchor.constraint(equalToConstant: EditorGeometry.decorationTabSize.width),
            tab.heightAnchor.constraint(equalToConstant: EditorGeometry.decorationTabSize.height),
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
        reveal.onKeptChanged = { [weak self] kept in self?.panelKept(kept) }
        place(panelOut: state.isDecorationPanelOpen)
        toolChanged(to: state.tool)
        panelKept(reveal.isKept)

        // `@Published` tells before the change: the new value is what comes with it.
        state.$isDecorationPanelOpen.dropFirst().removeDuplicates().sink { [weak self] open in
            self?.slide(open: open)
        }
        .store(in: &subscriptions)
        state.$tool.dropFirst().removeDuplicates().sink { [weak self] tool in
            self?.toolChanged(to: tool)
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
        decorationPanel.isHidden = !panelOut
    }

    /// How long the panel takes to come out of the edge, and to go back into it.
    static let slideOutDuration: TimeInterval = 0.22
    static let slideBackDuration: TimeInterval = 0.18

    /// Slides the panel out of the edge, or back into it; with no window to show it, or when the
    /// system is asked for less motion, it is there or gone at once.
    private func slide(open: Bool) {
        // A panel that was on its way back and is called out again is not to be hidden.
        hiding?.cancel()
        hiding = nil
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
        guard window != nil, !reduceMotion() else {
            place(panelOut: open)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = open ? Self.slideOutDuration : Self.slideBackDuration
            context.timingFunction = CAMediaTimingFunction(name: open ? .easeOut : .easeIn)
            context.allowsImplicitAnimation = true
            panelOffset.animator().constant = open ? 0 : EditorGeometry.decorationPanelWidth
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

    /// The user keeps the panel out, or let it go: it takes its column from the canvas, or gives
    /// it back. The canvas learns of its new size when it is laid out, and fits the zoom to it
    /// from there (`EditorScrollView`).
    private func panelKept(_ kept: Bool) {
        scrollToEdge.isActive = !kept
        scrollToPanel.isActive = kept
        let press: () -> Void = { [reveal] in reveal.tabClicked() }
        decorationTab.rootView = DecorationTab(state: state, isKept: kept, onPress: press)
    }

    /// The crop tool shows the picture and not its decoration, and has no panel and no tab.
    private func toolChanged(to tool: EditorTool) {
        decorationTab.isHidden = tool == .crop
        reveal.isAvailable = tool != .crop
    }

    // MARK: EdgeRevealTarget

    var isPanelShown: Bool { state.isDecorationPanelOpen }

    var canShowPanel: Bool { state.canShowDecorationPanel }

    var isPanelHeld: Bool {
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder.isDescendant(of: decorationPanel)
    }

    func setPanel(shown: Bool) {
        state.setDecorationPanel(open: shown)
    }

    // MARK: The pointer

    /// Where `point`, in this view, is as far as the panel goes.
    private func zone(at point: CGPoint) -> EdgeReveal.Zone {
        if !decorationTab.isHidden, decorationTab.frame.contains(point) { return .tab }
        if !decorationPanel.isHidden, decorationPanel.frame.contains(point) { return .panel }
        return .away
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
        reveal.pointerMoved(to: zone(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        reveal.pointerMoved(to: .away)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A window that is no longer the one in front gets no more moves of the mouse: the
        // pointer is as good as away.
        windowSubscription = window.map { window in
            NotificationCenter.default.publisher(
                for: NSWindow.didResignKeyNotification, object: window
            )
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.reveal.pointerMoved(to: .away) }
            }
        }
    }
}
