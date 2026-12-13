import AppKit

/// Which cursor the canvas shows where the mouse is (F-005): the arrow for the select tool, a
/// cross for a shape tool and for the crop tool, a ring as wide as the line or the brush for the
/// pen and the mosaic, the I-beam for text, and over a handle of the selected annotation, or of
/// the selection of the crop, the way it pulls.
enum EditorCursor: Equatable {
    case arrow
    case crosshair
    /// Inside the selection of the crop tool, where a drag carries it.
    case openHand
    /// While the selection, or the bar of the editing in place, is carried (F-014).
    case closedHand
    /// A ring of `diameter` points of the screen: what the pen or the mosaic covers.
    case brush(diameter: Int)
    /// The text tool, and the text that is being typed.
    case iBeam
    case resizeHorizontal
    case resizeVertical
    /// The two corners that are on the diagonal from the top left to the bottom right.
    case resizeTopLeftBottomRight
    /// The two corners that are on the diagonal from the top right to the bottom left.
    case resizeTopRightBottomLeft

    /// The cursor at `point`, which is in image points.
    ///
    /// The handles of what is selected come first, with whatever tool: that is where a press
    /// resizes. The ends of an arrow or a line get the cross, because an end can go any way, not
    /// along a diagonal or an axis. The box of the text that is being typed is text whatever the
    /// tool is: with the select tool a double click types in a text again.
    ///
    /// With the crop tool on it is the selection that has handles, and its inside is an open
    /// hand; anywhere else it is the cross, and a margin is not a place where nothing can be
    /// chosen.
    @MainActor
    static func at(_ point: CGPoint, in state: EditorState) -> EditorCursor {
        if state.tool == .crop {
            guard let selection = state.cropSelection else { return .crosshair }
            let reach = EditorState.handleReach / state.zoom.scale
            if let handle = CropGeometry.handle(at: point, of: selection, radius: reach) {
                return cursor(for: handle)
            }
            return selection.contains(point) ? .openHand : .crosshair
        }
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

    /// The cursor of the system for this one.
    ///
    /// A diagonal has a public cursor from macOS 15 on: the one of the corner of a window, the
    /// same that a pin has on its corners. Before that there are only private ones, which are not
    /// used, so the cross stands in for it.
    @MainActor
    var cursor: NSCursor {
        switch self {
        case .arrow: .arrow
        case .crosshair: .crosshair
        case .openHand: .openHand
        case .closedHand: .closedHand
        case .brush(let diameter): BrushCursor.cursor(diameter: diameter)
        case .iBeam: .iBeam
        case .resizeHorizontal: .resizeLeftRight
        case .resizeVertical: .resizeUpDown
        case .resizeTopLeftBottomRight, .resizeTopRightBottomLeft:
            if #available(macOS 15, *), let position = framePosition {
                NSCursor.frameResize(position: position, directions: .all)
            } else {
                .crosshair
            }
        }
    }

    /// For a diagonal, the corner of a window that has this cursor. The top left and the bottom
    /// right corners of a window have the same cursor, and so do the top right and the bottom
    /// left, so one of each pair stands for both. The other cursors are not of a corner: nil.
    @available(macOS 15, *)
    var framePosition: NSCursor.FrameResizePosition? {
        switch self {
        case .resizeTopLeftBottomRight: .topLeft
        case .resizeTopRightBottomLeft: .topRight
        case .arrow, .crosshair, .openHand, .closedHand, .brush, .iBeam, .resizeHorizontal,
            .resizeVertical:
            nil
        }
    }

    /// The cursor that pulls the way `handle` does.
    static func cursor(for handle: AnnotationHandle) -> EditorCursor {
        switch handle {
        case .left, .right: .resizeHorizontal
        case .top, .bottom: .resizeVertical
        case .topLeft, .bottomRight: .resizeTopLeftBottomRight
        case .topRight, .bottomLeft: .resizeTopRightBottomLeft
        case .start, .end: .crosshair
        }
    }
}
