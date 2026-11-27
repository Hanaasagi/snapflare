import AppKit

/// The cursor a pin shows for what is under the pointer (F-105, assumption 19): an open hand on
/// the picture and on the handle, because both can be grabbed, an arrow on the button, a closed
/// hand while the pin is moved, and the cursor of a window's corner or edge on the corners and
/// the edges.
///
/// A panel of an app that is not in front does not get the cursor it sets: the system keeps the
/// cursor of the app in front (ADR-017, ADR-023). So nothing depends on it. The controls are
/// drawn where they are, the border lights up where a press would take hold of it, and the
/// cursor is a hint on top of that, which shows while SnapFlare is the app in front.
enum PinCursor: Equatable {
    case arrow
    case openHand
    case closedHand
    case resize(PinGeometry.Corner)
    case resizeEdge(PinGeometry.Edge)

    static func cursor(over target: PinControls.Target, isMoving: Bool) -> PinCursor {
        if isMoving { return .closedHand }
        switch target {
        case .unpin: return .arrow
        case .dragHandle, .body: return .openHand
        case .corner(let corner): return .resize(corner)
        case .edge(let edge): return .resizeEdge(edge)
        }
    }

    var nsCursor: NSCursor {
        switch self {
        case .arrow: return .arrow
        case .openHand: return .openHand
        case .closedHand: return .closedHand
        case .resize(let corner):
            // macOS 15 has the diagonal cursors of a window's corners. Before that, only private
            // ones, which are not used, so the crosshair stands in for them.
            if #available(macOS 15, *) {
                return NSCursor.frameResize(position: corner.framePosition, directions: .all)
            }
            return .crosshair
        case .resizeEdge(let edge):
            if #available(macOS 15, *) {
                return NSCursor.frameResize(position: edge.framePosition, directions: .all)
            }
            return edge.changesWidth ? .resizeLeftRight : .resizeUpDown
        }
    }
}

@available(macOS 15, *)
extension PinGeometry.Corner {
    fileprivate var framePosition: NSCursor.FrameResizePosition {
        switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        }
    }
}

@available(macOS 15, *)
extension PinGeometry.Edge {
    fileprivate var framePosition: NSCursor.FrameResizePosition {
        switch self {
        case .left: .left
        case .right: .right
        case .top: .top
        case .bottom: .bottom
        }
    }
}
