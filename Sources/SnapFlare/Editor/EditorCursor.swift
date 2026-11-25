import AppKit

/// Which cursor the canvas shows where the mouse is (F-005): the arrow for the select tool, a
/// cross for a shape tool, a ring as wide as the line or the brush for the pen and the mosaic,
/// the I-beam for text, and over a handle of the selected annotation the way it pulls.
enum EditorCursor: Equatable {
    case arrow
    case crosshair
    /// A ring of `diameter` points of the screen: what the pen or the mosaic covers.
    case brush(diameter: Int)
    /// The text tool, and the text that is being typed.
    case iBeam
    case resizeHorizontal
    case resizeVertical

    /// The cursor at `point`, which is in image points.
    ///
    /// The handles of what is selected come first, with whatever tool: that is where a press
    /// resizes. The corners and the ends of an arrow get the cross, because macOS 14 has no public
    /// cursor for a diagonal. The box of the text that is being typed is text whatever the tool
    /// is: with the select tool a double click types in a text again.
    @MainActor
    static func at(_ point: CGPoint, in state: EditorState) -> EditorCursor {
        if let selected = state.selectedAnnotation,
            let handle = selected.handle(
                at: point, radius: EditorState.handleReach / state.zoom.scale)
        {
            return cursor(for: handle)
        }
        if let editing = state.textEditing, editing.annotation.box.contains(point) {
            return .iBeam
        }
        guard let kind = state.tool.kind else { return .arrow }
        if kind == .text { return .iBeam }
        guard kind.isStroke else { return .crosshair }
        let width = state.toolStyle(of: kind).width.points(for: kind)
        return .brush(diameter: BrushCursor.diameter(width: width, scale: state.zoom.scale))
    }

    @MainActor
    var cursor: NSCursor {
        switch self {
        case .arrow: .arrow
        case .crosshair: .crosshair
        case .brush(let diameter): BrushCursor.cursor(diameter: diameter)
        case .iBeam: .iBeam
        case .resizeHorizontal: .resizeLeftRight
        case .resizeVertical: .resizeUpDown
        }
    }

    private static func cursor(for handle: AnnotationHandle) -> EditorCursor {
        switch handle {
        case .left, .right: .resizeHorizontal
        case .top, .bottom: .resizeVertical
        case .topLeft, .topRight, .bottomRight, .bottomLeft, .start, .end: .crosshair
        }
    }
}
