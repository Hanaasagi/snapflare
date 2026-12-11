import CoreGraphics

/// Where the picture is on the canvas of the editor (F-005, M10.2).
///
/// The canvas is the picture with a border of `EditorGeometry.canvasPadding` all round it. The
/// picture is the whole screenshot, or the part of it that is kept; the annotations keep the
/// places they have on the screenshot, whatever the crop is. So the corner of the picture is the
/// corner of the border, and a point of the screenshot is that far from it: the points of the
/// screenshot, of the annotations and of the mouse are moved by one offset to the points of the
/// canvas, and back.
///
/// All of it is arithmetic on points and sizes, so the views can stay thin and the rules are
/// tested without one.
enum EditorCanvasGeometry {
    /// The size of the canvas that shows `picture`: the picture and its border.
    static func canvasSize(forPicture picture: CGRect) -> CGSize {
        CGSize(
            width: picture.width + 2 * EditorGeometry.canvasPadding,
            height: picture.height + 2 * EditorGeometry.canvasPadding)
    }

    /// How far a point of the screenshot is moved to be a point of the canvas that shows
    /// `picture`: the border, less where the picture begins.
    static func offset(forPicture picture: CGRect) -> CGVector {
        CGVector(
            dx: EditorGeometry.canvasPadding - picture.minX,
            dy: EditorGeometry.canvasPadding - picture.minY)
    }

    /// The point of the canvas where `point` of the screenshot is. A point that is not in the
    /// picture is in the border or past it, where nothing is drawn.
    static func canvasPoint(forImagePoint point: CGPoint, picture: CGRect) -> CGPoint {
        let offset = offset(forPicture: picture)
        return CGPoint(x: point.x + offset.dx, y: point.y + offset.dy)
    }

    /// The point of the screenshot that is at `point` of the canvas: the way back.
    static func imagePoint(forCanvasPoint point: CGPoint, picture: CGRect) -> CGPoint {
        let offset = offset(forPicture: picture)
        return CGPoint(x: point.x - offset.dx, y: point.y - offset.dy)
    }

    /// The rectangle of the canvas where `rect` of the screenshot is.
    static func canvasRect(forImageRect rect: CGRect, picture: CGRect) -> CGRect {
        let offset = offset(forPicture: picture)
        return rect.offsetBy(dx: offset.dx, dy: offset.dy)
    }

    /// Where the visible part of the canvas starts after the picture has gone from `before` to
    /// `after`, with the zoom as it is: what was on the screen is still there, at the same place.
    /// The canvas has its corner where the corner of the picture is, so the visible part moves
    /// by how far that is. It is held to the new canvas, and in the middle of it when the canvas
    /// is smaller than what is visible, as the clip view of the editor does.
    ///
    /// - Parameters:
    ///   - origin: Where the visible part starts on the canvas of `before`.
    ///   - visibleSize: The size of the visible part, in points of the canvas.
    static func visibleOrigin(
        _ origin: CGPoint, visibleSize: CGSize, afterPictureChangeFrom before: CGRect,
        to after: CGRect
    ) -> CGPoint {
        let moved = CGPoint(
            x: origin.x + before.minX - after.minX, y: origin.y + before.minY - after.minY)
        return EditorGeometry.constrainedOrigin(
            moved, visibleSize: visibleSize, canvasSize: canvasSize(forPicture: after))
    }
}
