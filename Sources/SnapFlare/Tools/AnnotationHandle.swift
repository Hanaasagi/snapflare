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
