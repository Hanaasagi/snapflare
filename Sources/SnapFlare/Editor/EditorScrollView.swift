import AppKit
import Combine

/// The scroll view around the canvas (F-005). It scrolls and magnifies, and keeps the zoom of
/// `EditorState` and its own magnification the same, whichever of the two moves first:
///
/// - the state zooms (the buttons, the keys, a fit that follows the window): the scroll view
///   magnifies, around the middle of what is in the window;
/// - the scroll view magnifies (a pinch): the state takes the scale as one the user chose;
/// - the window changes size: the state is told the viewport, and a fit follows it.
final class EditorScrollView: NSScrollView {
    private let state: EditorState
    private var subscriptions = Set<AnyCancellable>()
    /// Set while the scroll view is being zoomed by the state, so that it is not taken for a pinch.
    private var isApplyingZoom = false
    private var beforeCrop: (frame: CGRect, origin: CGPoint)?

    init(canvas: EditorCanvasView, state: EditorState) {
        self.state = state
        super.init(frame: .zero)

        contentView = EditorClipView()
        documentView = canvas
        backgroundColor = .underPageBackgroundColor
        drawsBackground = true
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        allowsMagnification = true
        minMagnification = EditorGeometry.minimumScale
        maxMagnification = EditorGeometry.maximumScale
        apply(scale: state.zoom.scale)

        state.cropViewportChanges.sink { [weak self] change in
            MainActor.assumeIsolated { self?.cropViewportChanged(change) }
        }
        .store(in: &subscriptions)

        // The state is about to zoom: this is the scale it zooms to.
        state.$zoom.sink { [weak self] zoom in
            MainActor.assumeIsolated { self?.apply(scale: zoom.scale) }
        }
        .store(in: &subscriptions)

        // The window changed size, or a scroller came or went: what is left for the canvas.
        contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.publisher(
            for: NSView.frameDidChangeNotification, object: contentView
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.viewportChanged() }
        }
        .store(in: &subscriptions)

        // Scrolling and magnifying both move the bounds of the clip view. A magnification the state
        // did not ask for is the user's.
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.publisher(
            for: NSView.boundsDidChangeNotification, object: contentView
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.magnificationChanged() }
        }
        .store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func cropViewportChanged(_ change: EditorState.CropViewportChange) {
        switch change {
        case .remember:
            beforeCrop = (state.frame, contentView.bounds.origin)
        case .restore:
            guard let saved = beforeCrop else { return }
            beforeCrop = nil
            // History can change the committed frame while the crop tool stays open.
            let origin = EditorCanvasGeometry.visibleOrigin(
                saved.origin, visibleSize: contentView.bounds.size,
                afterPictureChangeFrom: saved.frame, to: state.frame)
            contentView.scroll(to: origin)
            reflectScrolledClipView(contentView)
        case .discard:
            beforeCrop = nil
        case .reveal(let crop):
            // Undo can move the choice to the other end of a long screenshot. Keep the
            // user's position whenever the choice is already in view.
            let box = EditorCanvasGeometry.canvasRect(forImageRect: crop, picture: state.frame)
            let visible = contentView.bounds
            guard !visible.intersects(box) else { return }
            let center = CGPoint(x: box.midX - visible.width / 2, y: box.midY - visible.height / 2)
            let target = CGRect(origin: center, size: visible.size)
            contentView.scroll(to: contentView.constrainBoundsRect(target).origin)
            reflectScrolledClipView(contentView)
        }
    }

    /// Magnifies to `scale` about the middle of what is in the window.
    private func apply(scale: CGFloat) {
        guard abs(magnification - scale) > 0.000_001 else { return }
        isApplyingZoom = true
        defer { isApplyingZoom = false }
        let visible = documentVisibleRect
        setMagnification(scale, centeredAt: CGPoint(x: visible.midX, y: visible.midY))
    }

    private func viewportChanged() {
        state.viewportChanged(to: contentSize)
    }

    private func magnificationChanged() {
        guard !isApplyingZoom, abs(magnification - state.zoom.scale) > 0.0005 else { return }
        state.userZoomed(to: magnification)
    }
}
