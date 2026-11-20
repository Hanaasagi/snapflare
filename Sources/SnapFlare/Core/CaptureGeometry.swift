import CoreGraphics

/// A display as AppKit sees it: `frame` is in global coordinates whose origin is the bottom-left
/// corner of the primary display, the same space as `NSEvent.mouseLocation`.
struct DisplayInfo: Equatable, Sendable {
    let id: CGDirectDisplayID
    let frame: CGRect
}

/// Pure geometry for the capture pipeline, kept free of AppKit so it can be tested with plain data.
enum CaptureGeometry {
    /// The display under `point`.
    ///
    /// The mouse can sit exactly on an outer edge, which `CGRect.contains` treats as outside, or
    /// in a gap between displays that do not touch. Both cases fall back to the nearest display.
    /// Returns nil only when `displays` is empty.
    static func display(containing point: CGPoint, in displays: [DisplayInfo]) -> DisplayInfo? {
        if let hit = displays.first(where: { $0.frame.contains(point) }) {
            return hit
        }
        return displays.min {
            distance(from: point, to: $0.frame) < distance(from: point, to: $1.frame)
        }
    }

    /// Whole-pixel size of `pointSize` on a display that has `scale` pixels per point.
    static func pixelSize(of pointSize: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        (Int((pointSize.width * scale).rounded()), Int((pointSize.height * scale).rounded()))
    }

    /// Distance from a point to the closest point of a rectangle; zero when it is inside.
    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
