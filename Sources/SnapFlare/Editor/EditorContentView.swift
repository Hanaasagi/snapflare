import AppKit
import Combine
import SwiftUI

/// What fills the content of the editor window (F-005): the main bar, the attribute bar, and the
/// canvas in its scroll view, with the two buttons of the crop tool over the canvas (M10.2), what
/// the automatic mosaic shows over it (F-103), and the panel of the decoration beside it (M10.3).
///
/// The two bars are SwiftUI in a hosting view, as high as `EditorGeometry` says and no higher,
/// whatever they show. That keeps the canvas where it is when the tool, the selection or the
/// zoom text changes (ADR-018). The scroll view has what is left: all of the width, or what the
/// panel leaves while it is open. The bars keep their width either way.
final class EditorContentView: NSView {
    let mainBar: NSHostingView<EditorMainBar>
    let attributeBar: NSHostingView<EditorAttributeBar>
    let scrollView: EditorScrollView
    /// The panel of the decoration, on the right of the canvas and under the bars. It is there
    /// while `EditorState.isDecorationPanelOpen`, and hidden, with no room, while it is not.
    let decorationPanel: NSHostingView<DecorationPanel>
    /// The canvas ends at the edge of the window, or at the panel: one of the two is on.
    private lazy var scrollToEdge = scrollView.trailingAnchor.constraint(equalTo: trailingAnchor)
    private lazy var scrollToPanel = scrollView.trailingAnchor.constraint(
        equalTo: decorationPanel.leadingAnchor)
    private var panelOpenness: AnyCancellable?
    /// The ✕ and ✓ under what the crop tool has chosen: over the canvas and nothing else, and not
    /// in the way of the mouse except at the buttons and the room between them. Under the veil of
    /// the automatic mosaic.
    let cropOverlay: EditorCropOverlayView
    /// The veil, its capsule and the note: over the canvas and nothing else, and not in the way of
    /// the mouse except at the Stop button.
    let overlay: AutoMosaicOverlayView

    /// - Parameters:
    ///   - auto: The automatic mosaic of the editor, whose button is on the main bar.
    ///   - onSave: The Save button of the main bar.
    ///   - onCopy: The Copy button of the main bar.
    @MainActor
    init(
        shot: Shot, state: EditorState, auto: AutoMosaic, onSave: @escaping () -> Void,
        onCopy: @escaping () -> Void
    ) {
        mainBar = NSHostingView(
            rootView: EditorMainBar(state: state, auto: auto, onSave: onSave, onCopy: onCopy))
        attributeBar = NSHostingView(rootView: EditorAttributeBar(state: state))
        decorationPanel = NSHostingView(rootView: DecorationPanel(state: state))
        // The panel has the size it is given, and does not ask the window for any.
        decorationPanel.sizingOptions = []
        // How much the veil dims the picture is what the picture calls for, taken once, here.
        let overlay = AutoMosaicOverlayView(
            auto: auto, dim: AutoMosaicVeilDim(picture: shot.image))
        self.overlay = overlay
        let cropOverlay = EditorCropOverlayView(state: state)
        self.cropOverlay = cropOverlay
        // The canvas sets the pointer over its whole area, also under the capsule of the overlay
        // and the buttons of the crop, so it asks them where they are: there the pointer is the
        // arrow.
        scrollView = EditorScrollView(
            canvas: EditorCanvasView(
                shot: shot, state: state,
                isCovered: {
                    overlay.capsuleCovers(windowPoint: $0) || cropOverlay.covers(windowPoint: $0)
                }),
            state: state)
        super.init(frame: .zero)

        for subview in [mainBar, attributeBar, scrollView, decorationPanel, cropOverlay, overlay] {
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
            decorationPanel.topAnchor.constraint(equalTo: attributeBar.bottomAnchor),
            decorationPanel.trailingAnchor.constraint(equalTo: trailingAnchor),
            decorationPanel.bottomAnchor.constraint(equalTo: bottomAnchor),
            decorationPanel.widthAnchor.constraint(
                equalToConstant: EditorGeometry.decorationPanelWidth),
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
        showPanel(state.isDecorationPanelOpen)
        // `@Published` tells before the change: the new value is what comes with it.
        panelOpenness = state.$isDecorationPanelOpen.removeDuplicates().sink { [weak self] open in
            self?.showPanel(open)
        }
    }

    /// Makes room for the panel, or gives the room back to the canvas. The canvas learns of its
    /// new size when it is laid out, and fits the zoom to it from there (`EditorScrollView`).
    private func showPanel(_ open: Bool) {
        decorationPanel.isHidden = !open
        scrollToEdge.isActive = !open
        scrollToPanel.isActive = open
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
