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
    // The middle of an arrow: it bends the line into a curve (M11.11). A line has none.
    case bend
    case calloutTip
    // The size handle of a text: it gives its words another size, and does not stretch its box.
    case textSize
}

extension AnnotationHandle {
    /// The eight handles of a box and where they are, the corners first.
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
}
