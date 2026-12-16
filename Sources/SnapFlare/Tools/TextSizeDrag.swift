import CoreGraphics

/// The handle of a text (M10.7): dragging it gives the words another size, one of the eight of
/// `TextSize`, and does not stretch the box. The size follows how far the mouse is from the top
/// left corner of the box along its diagonal, in times what it was when the drag began.
enum TextSizeDrag {
    /// The size for a mouse at `point`, for a text of `size` whose box is `box` as the drag began.
    /// With the mouse on the bottom right corner of the box it is the size the text has; twice as
    /// far from the top left corner is twice the size, as near as the sizes go. The size is kept
    /// when the box has no size to count from.
    static func size(at point: CGPoint, of box: CGRect, from size: TextSize) -> TextSize {
        let diagonal = box.width * box.width + box.height * box.height
        guard diagonal > 0 else { return size }
        let along =
            ((point.x - box.minX) * box.width + (point.y - box.minY) * box.height) / diagonal
        return TextSize.nearest(toPoints: size.points * max(along, 0))
    }
}
