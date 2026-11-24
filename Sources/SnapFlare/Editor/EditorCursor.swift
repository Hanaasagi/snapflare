import AppKit

/// Which cursor the canvas shows where the mouse is (F-005): the arrow for the select tool, a
/// cross for a drawing tool, and over a handle of the selected annotation the way it pulls.
enum EditorCursor: Equatable {
    case arrow
    case crosshair
    case resizeHorizontal
    case resizeVertical

    /// The cursor at `point`, which is in image points.
    ///
    /// The handles of what is selected come first, with whatever tool: that is where a press
    /// resizes. The corners and the ends of an arrow get the cross, because macOS 14 has no public
    /// cursor for a diagonal.
    @MainActor
    static func at(_ point: CGPoint, in state: EditorState) -> EditorCursor {
        if let selected = state.selectedAnnotation,
            let handle = selected.handle(
                at: point, radius: EditorState.handleReach / state.zoom.scale)
        {
            return cursor(for: handle)
        }
        return state.tool == .select ? .arrow : .crosshair
    }

    var cursor: NSCursor {
        switch self {
        case .arrow: .arrow
        case .crosshair: .crosshair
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
