import CoreGraphics

/// Where the hover tooltip sits relative to the control it names (M12.5, ADR-065). Pure placement
/// in screen coordinates, y growing upward as AppKit's: the tip is a small card that pops above
/// the control, centered on it, flips below when there is no room above, and is clamped into the
/// visible part of the screen so it never hangs off an edge. Only CoreGraphics, so a test drives it
/// without a window.
enum ToolTipGeometry {
    /// The breath between the control and the tip.
    static let gap: CGFloat = 6

    /// The bottom-left origin of a tip of `size` naming the control at `anchor`, kept within
    /// `screen`. Above the control when it fits there, below when it does not; centered on the
    /// control horizontally and clamped into the screen. When neither side has room (a control
    /// taller than the screen), the tip stays above, clamped vertically.
    static func origin(for size: CGSize, anchor: CGRect, screen: CGRect) -> CGPoint {
        let x = clamped(
            anchor.midX - size.width / 2, low: screen.minX, high: screen.maxX - size.width)
        let above = anchor.maxY + gap
        if above + size.height <= screen.maxY {
            return CGPoint(x: x, y: above)
        }
        let below = anchor.minY - gap - size.height
        if below >= screen.minY {
            return CGPoint(x: x, y: below)
        }
        let y = clamped(above, low: screen.minY, high: screen.maxY - size.height)
        return CGPoint(x: x, y: y)
    }

    /// The control's rect on the screen, from its frame in SwiftUI's global space (points, y
    /// growing downward from the top left of the window's content) and the window's content rect
    /// on the screen (AppKit, y growing upward). Pure, so a test drives it without a window.
    static func screenRect(global: CGRect, content: CGRect) -> CGRect {
        CGRect(
            x: content.minX + global.minX, y: content.maxY - global.maxY,
            width: global.width, height: global.height)
    }

    /// `value` kept in `low...high`; when the range is empty (the tip is wider or taller than the
    /// screen), the low edge wins, so the tip starts at the screen's edge rather than past it.
    private static func clamped(_ value: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
        min(max(value, low), max(low, high))
    }
}
