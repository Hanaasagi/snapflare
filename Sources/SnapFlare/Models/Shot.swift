import CoreGraphics

/// One captured screen image, in native pixels and without the mouse cursor.
struct Shot: Sendable {
    let image: CGImage
    /// Pixels per point of the display the image came from (2 on a Retina display).
    let scale: CGFloat

    var pixelCount: Int { image.width * image.height }

    /// The size the image takes up on its display, in points.
    var pointSize: CGSize {
        CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }
}
