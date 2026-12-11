import CoreGraphics

/// A place of an annotation the mouse can take hold of to change its shape.
enum AnnotationHandle: Sendable, Hashable {
    // The eight of a rectangle and of an ellipse: the corners, and the middle of each edge.
    case topLeft
    case topRight
    case bottomRight
    case bottomLeft
    case top
    case right
    case bottom
    case left
    // The two ends of an arrow.
    case start
    case end
}

extension AnnotationHandle {
    /// The eight handles of a box and where they are. When two are at the same distance from the
    /// mouse the first wins: the corners before the middles of the edges.
    static func positions(ofBox box: CGRect) -> [(handle: AnnotationHandle, position: CGPoint)] {
        [
            (.topLeft, CGPoint(x: box.minX, y: box.minY)),
            (.topRight, CGPoint(x: box.maxX, y: box.minY)),
            (.bottomRight, CGPoint(x: box.maxX, y: box.maxY)),
            (.bottomLeft, CGPoint(x: box.minX, y: box.maxY)),
            (.top, CGPoint(x: box.midX, y: box.minY)),
            (.right, CGPoint(x: box.maxX, y: box.midY)),
            (.bottom, CGPoint(x: box.midX, y: box.maxY)),
            (.left, CGPoint(x: box.minX, y: box.midY)),
        ]
    }

    /// The handle of `positions` within `radius` of `point`, the nearest one when there are
    /// several, and the first of those that are as near.
    static func nearest(
        to point: CGPoint, in positions: [(handle: AnnotationHandle, position: CGPoint)],
        radius: CGFloat
    ) -> AnnotationHandle? {
        var nearest: (handle: AnnotationHandle, distance: CGFloat)?
        for (handle, position) in positions {
            let distance = hypot(point.x - position.x, point.y - position.y)
            guard distance <= radius else { continue }
            if let current = nearest, current.distance <= distance { continue }
            nearest = (handle, distance)
        }
        return nearest?.handle
    }
}
