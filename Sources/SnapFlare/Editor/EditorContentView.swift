import AppKit
import SwiftUI

/// What fills the content of the editor window (F-005): the main bar, the attribute bar, and the
/// canvas in its scroll view.
///
/// The two bars are SwiftUI in a hosting view, as high as `EditorGeometry` says and no higher,
/// whatever they show. That keeps the canvas where it is when the tool, the selection or the
/// zoom text changes (ADR-018). The scroll view has what is left.
final class EditorContentView: NSView {
    let mainBar: NSHostingView<EditorMainBar>
    let attributeBar: NSHostingView<EditorAttributeBar>
    let scrollView: EditorScrollView

    /// - Parameters:
    ///   - onSave: The Save button of the main bar.
    ///   - onCopy: The Copy button of the main bar.
    @MainActor
    init(
        shot: Shot, state: EditorState, onSave: @escaping () -> Void,
        onCopy: @escaping () -> Void
    ) {
        mainBar = NSHostingView(
            rootView: EditorMainBar(state: state, onSave: onSave, onCopy: onCopy))
        attributeBar = NSHostingView(rootView: EditorAttributeBar(state: state))
        scrollView = EditorScrollView(
            canvas: EditorCanvasView(shot: shot, state: state), state: state)
        super.init(frame: .zero)

        for subview in [mainBar, attributeBar, scrollView] {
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
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
