import CoreGraphics

extension CGPoint {
    /// The point `offset` away. A handle that stands outside its shape is dragged with the part
    /// of the shape it moves kept at the distance it was from the press, and this is where that
    /// part goes while the mouse is at this point.
    func shifted(by offset: CGSize) -> CGPoint {
        CGPoint(x: x + offset.width, y: y + offset.height)
    }
}
