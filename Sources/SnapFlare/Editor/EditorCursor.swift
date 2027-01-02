import AppKit

/// Which cursor the canvas shows where the mouse is (F-005): the arrow for the select tool, four
/// arrows over an annotation that it can take hold of (M10.7: the cursor is all of the hint, the
/// annotation is not drawn on), a cross for a shape tool and for the crop tool, a ring as wide as
/// the line or the brush for the pen and the mosaic, the I-beam for text, and over a handle or an
/// edge of the selected annotation, or of the selection of the crop, the way it pulls.
enum EditorCursor: Equatable {
    case arrow
    case crosshair
    /// The select tool over an annotation: a press takes hold of it, and a drag carries it.
    case move
    /// Inside the selection of the crop tool, where a drag carries it.
    case openHand
    /// While the selection, or the bar of the editing in place, is carried (F-014).
    case closedHand
    /// A ring of `diameter` points of the screen: what the pen or the mosaic covers.
    case brush(diameter: Int)
    /// A hollow footprint `height` points of the screen tall: the band a highlighter paints
    /// (M12.7), as tall as the band and as long as its tip.
    case band(height: Int)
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
    /// The handles and the edges of what is selected come first, with whatever tool: that is where
    /// a press resizes. The ends of an arrow or a line get the cross, because an end can go any
    /// way, not along a diagonal or an axis. The box of the text that is being typed is text
    /// whatever the tool is: with the select tool a double click types in a text again.
    ///
    /// With the select tool, over the body of an annotation, selected or not, it is the four
    /// arrows: that is the whole of the hint that a press there takes hold of it.
    ///
    /// With the crop tool on it is the selection that has handles, and its inside is an open
    /// hand; anywhere else it is the cross, and a margin is not a place where nothing can be
    /// chosen.
    @MainActor
    static func at(_ point: CGPoint, in state: EditorState) -> EditorCursor {
        if state.isPointingCallout { return .crosshair }
        if state.tool == .crop {
            guard let selection = state.cropSelection else { return .crosshair }
            let marks = FrameChrome(region: selection, unit: 1 / state.zoom.scale)
            if let handle = marks.grab(at: point) {
                return cursor(for: handle)
            }
            return selection.contains(point) ? .openHand : .crosshair
        }
        switch state.chromeGrab(at: point) {
        case .handle(let handle)?, .edge(let handle)?:
            return cursor(for: handle)
        case nil:
            break
        }
        if let editing = state.textEditing, editing.annotation.box.contains(point) {
            return .iBeam
        }
        guard let kind = state.tool.kind else {
            guard let hit = state.annotationBody(at: point) else { return .arrow }
            return hit.hitsTail(at: point) ? .arrow : .move
        }
        if kind == .text {
            if let text = state.textAnnotation(at: point), !text.box.contains(point) {
                return .arrow
            }
            return .iBeam
        }
        guard kind.isStroke else { return .crosshair }
        if kind == .highlight {
            let band = state.toolStyle(of: kind).highlightWidth.height
            return .band(height: BrushCursor.bandHeight(width: band, scale: state.zoom.scale))
        }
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
        case .move: MoveCursor.cursor
        case .openHand: .openHand
        case .closedHand: .closedHand
        case .brush(let diameter): BrushCursor.cursor(diameter: diameter)
        case .band(let height): BrushCursor.bandCursor(height: height)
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
        case .arrow, .crosshair, .move, .openHand, .closedHand, .brush, .band, .iBeam,
            .resizeHorizontal, .resizeVertical:
            nil
        }
    }

    /// The cursor that pulls the way `handle` does.
    static func cursor(for handle: AnnotationHandle) -> EditorCursor {
        switch handle {
        case .left, .right: .resizeHorizontal
        case .top, .bottom: .resizeVertical
        // The handle of a text is on its bottom right corner, and pulls along that diagonal.
        case .topLeft, .bottomRight, .textSize: .resizeTopLeftBottomRight
        case .topRight, .bottomLeft: .resizeTopRightBottomLeft
        case .start, .end, .bend, .calloutTip: .crosshair
        }
    }
}
