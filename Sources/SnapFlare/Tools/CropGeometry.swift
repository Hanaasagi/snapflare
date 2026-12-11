import CoreGraphics

/// The rectangle a crop keeps (F-005, ADR-037) as arithmetic: drawing it with the mouse, moving
/// it, changing its size with a handle, finding the handle the mouse is on, putting it on the
/// pixels, and finding the room for the two buttons that apply it or give it up.
///
/// Everything is in image points, and the rectangle is kept inside the picture: the part of the
/// image the editor shows, which is all of it until a crop has been applied. The functions have
/// no state, so they are tested without a window.
enum CropGeometry {
    /// No side of a selection is shorter than this, in image points.
    static let minimumSide: CGFloat = 8
    /// How far the buttons are from the selection, below it or above it, in points of the screen.
    static let buttonGap: CGFloat = 8
    /// How far the buttons are from the edge of what can be seen, in points of the screen.
    static let buttonMargin: CGFloat = 8
    /// How far above the bottom edge of the selection the buttons are, when they have to be
    /// inside it, in points of the screen.
    static let buttonInset: CGFloat = 10

    // MARK: Drawing and changing the selection

    /// The selection a drag from `anchor` to `mouse` makes, or nil while it is a click. One
    /// corner is where the mouse went down, the opposite one follows the mouse, either way, and
    /// both are kept inside `picture`. A side is not shorter than `minimumSide`, on the side the
    /// mouse is on, or on the other side when the picture ends there.
    ///
    /// A drag that does not go as far as a drag has to (`AnnotationCreation.minimumDrag`) along
    /// one side at least is a click: it makes nothing, so that the click that is meant to take
    /// the pointer somewhere does not leave a selection behind.
    static func selection(from anchor: CGPoint, to mouse: CGPoint, within picture: CGRect)
        -> CGRect?
    {
        let start = AnnotationCreation.clamped(anchor, to: picture)
        let end = AnnotationCreation.clamped(mouse, to: picture)
        let dx = end.x - start.x
        let dy = end.y - start.y
        guard abs(dx) >= AnnotationCreation.minimumDrag || abs(dy) >= AnnotationCreation.minimumDrag
        else { return nil }

        let x = AnnotationSpan.end(
            moving: end.x, anchor: start.x, within: picture.minX...picture.maxX, direction: dx,
            minimum: minimumSide)
        let y = AnnotationSpan.end(
            moving: end.y, anchor: start.y, within: picture.minY...picture.maxY, direction: dy,
            minimum: minimumSide)
        return CGRect(
            x: min(start.x, x), y: min(start.y, y), width: abs(x - start.x),
            height: abs(y - start.y))
    }

    /// `selection` moved by `delta`, but not out of `picture`. Its size does not change; one as
    /// large as the picture has nowhere to go.
    static func moved(_ selection: CGRect, by delta: CGSize, within picture: CGRect) -> CGRect {
        CGRect(
            x: max(picture.minX, min(selection.minX + delta.width, picture.maxX - selection.width)),
            y: max(
                picture.minY, min(selection.minY + delta.height, picture.maxY - selection.height)),
            width: selection.width, height: selection.height)
    }

    /// `selection` with the edges that `handle` stands for taken to `mouse`, inside `picture`: a
    /// corner moves two edges and a middle moves one, and the others stay. Taken past the
    /// opposite edge it turns over. A side is not shorter than `minimumSide`.
    static func resized(
        _ selection: CGRect, _ handle: AnnotationHandle, to mouse: CGPoint,
        within picture: CGRect
    ) -> CGRect {
        let corners = AnnotationSpan.resized(
            selection, by: handle, to: mouse, within: picture, minimum: minimumSide)
        return CGRect(
            x: corners.topLeft.x, y: corners.topLeft.y,
            width: corners.bottomRight.x - corners.topLeft.x,
            height: corners.bottomRight.y - corners.topLeft.y)
    }

    // MARK: Handles

    /// The eight handles of `selection` and where they are, the corners first.
    static func handlePositions(of selection: CGRect)
        -> [(handle: AnnotationHandle, position: CGPoint)]
    {
        AnnotationHandle.positions(ofBox: selection)
    }

    /// The handle within `radius` of `point`, the nearest one when there are several.
    static func handle(at point: CGPoint, of selection: CGRect, radius: CGFloat)
        -> AnnotationHandle?
    {
        AnnotationHandle.nearest(
            to: point, in: handlePositions(of: selection), radius: radius)
    }

    // MARK: Pixels

    /// `selection` with its four edges on the nearest lines between pixels, for a screenshot that
    /// has `scale` pixels to an image point (2 on a Retina display), kept inside `picture` and at
    /// least one pixel wide and high. What the user chose and what is cut out differ by half a
    /// pixel at most, and what is cut out has no half pixel at its edge.
    static func aligned(_ selection: CGRect, scale: CGFloat, within picture: CGRect) -> CGRect {
        let x = snapped(
            selection.minX, selection.maxX, within: picture.minX...picture.maxX, scale: scale)
        let y = snapped(
            selection.minY, selection.maxY, within: picture.minY...picture.maxY, scale: scale)
        return CGRect(
            x: x.start / scale, y: y.start / scale, width: (x.end - x.start) / scale,
            height: (y.end - y.start) / scale)
    }

    /// One axis of `aligned`, in pixels: both edges rounded, the start not on the last pixel and
    /// the end not before the next line.
    private static func snapped(
        _ low: CGFloat, _ high: CGFloat, within range: ClosedRange<CGFloat>, scale: CGFloat
    ) -> (start: CGFloat, end: CGFloat) {
        let first = (range.lowerBound * scale).rounded()
        let last = (range.upperBound * scale).rounded()
        let start = min(max((low * scale).rounded(), first), max(first, last - 1))
        let end = min(max((high * scale).rounded(), start + 1), max(last, start + 1))
        return (start, end)
    }

    /// The pixels `rect` covers, for a screenshot that has `scale` pixels to an image point: the
    /// edges times the scale, to the nearest line. The origin is the top left corner of the
    /// screenshot, as for the image.
    static func pixels(of rect: CGRect, scale: CGFloat) -> CGRect {
        let minX = (rect.minX * scale).rounded()
        let maxX = (rect.maxX * scale).rounded()
        let minY = (rect.minY * scale).rounded()
        let maxY = (rect.maxY * scale).rounded()
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    // MARK: The buttons

    /// Where the two buttons, `size` large together, go for a selection: under it, in the middle,
    /// `buttonGap` away. With no room under it they go above it, and with none above either,
    /// inside it near its bottom edge. Wherever they are they are kept `buttonMargin` inside
    /// `visible`, the part of the picture that can be seen; when that is smaller than they are,
    /// the top left corner of it wins.
    ///
    /// All the rectangles are in the same units, those of the screen, and the y axis points down.
    static func buttonFrame(under selection: CGRect, size: CGSize, within visible: CGRect)
        -> CGRect
    {
        let lowest = visible.maxY - buttonMargin - size.height
        var y = selection.maxY + buttonGap
        if y > lowest {
            let above = selection.minY - buttonGap - size.height
            y =
                above >= visible.minY + buttonMargin
                ? above : selection.maxY - buttonInset - size.height
        }
        let x = selection.midX - size.width / 2
        return CGRect(
            x: max(visible.minX + buttonMargin, min(x, visible.maxX - buttonMargin - size.width)),
            y: max(visible.minY + buttonMargin, min(y, lowest)),
            width: size.width, height: size.height)
    }
}
