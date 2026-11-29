import CoreGraphics

/// The part of a display that a scrolling capture looks at, in the terms of the sampler (F-101).
///
/// Every side is a whole number of pixels, so that the pictures of the area have the size that
/// the area says and the system has nothing to resample.
struct ScrollSamplingArea: Equatable, Sendable {
    let displayID: CGDirectDisplayID
    /// The area in points, in the space of the display itself: the origin is the top left corner
    /// of the display. That is how a source rectangle of ScreenCaptureKit is taken to be given;
    /// the header does not say where its origin is, so a real Mac has to confirm it (F-101, L4).
    let sourceRect: CGRect
    /// The area in pixels, counted from the top left of the picture of the whole display.
    let pixelRect: CGRect
    /// Pixels per point of the display.
    let scale: CGFloat

    var pixelWidth: Int { Int(pixelRect.width) }
    var pixelHeight: Int { Int(pixelRect.height) }

    /// The area that `region`, in global points like the rectangle of a selection, covers on
    /// `display`. Nil if it has no pixel there.
    init?(region: CGRect, in display: DisplayInfo, scale: CGFloat) {
        guard scale > 0 else { return nil }
        let pixels = SelectionGeometry.cropRect(of: region, in: display.frame, scale: scale)
        guard pixels.width >= 1, pixels.height >= 1 else { return nil }
        displayID = display.id
        pixelRect = pixels
        sourceRect = CGRect(
            x: pixels.minX / scale, y: pixels.minY / scale, width: pixels.width / scale,
            height: pixels.height / scale)
        self.scale = scale
    }
}
