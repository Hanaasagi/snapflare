import AppKit

/// The clip view of the canvas, which keeps the canvas in the middle when it is smaller than the
/// window. The system's own puts a small document in the top left corner (F-005).
final class EditorClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        guard let document = documentView else {
            return super.constrainBoundsRect(proposedBounds)
        }
        var bounds = proposedBounds
        bounds.origin = EditorGeometry.constrainedOrigin(
            proposedBounds.origin, visibleSize: proposedBounds.size,
            canvasSize: document.frame.size)
        return bounds
    }
}
