import AppKit

/// The cursor a pin shows for what is under the pointer (F-105, assumption 19): an open hand on
/// the picture and on the handle, because both can be grabbed, an arrow on the button, a closed
/// hand while the pin is moved, and the cursor of a corner on the corners.
///
/// A panel that never becomes key does not always get the cursor it sets: the system often puts
/// its own back while another app is in front. So nothing depends on it. The controls are drawn
/// where they are, and the cursor is a hint on top of that.
enum PinCursor: Equatable {
    case arrow
    case openHand
    case closedHand
    case resize(PinGeometry.Corner)

    static func cursor(over target: PinControls.Target, isMoving: Bool) -> PinCursor {
        if isMoving { return .closedHand }
        switch target {
        case .unpin: return .arrow
        case .dragHandle, .body: return .openHand
        case .corner(let corner): return .resize(corner)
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
