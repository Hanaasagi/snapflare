import CoreGraphics

/// The part of a display that a scrolling capture looks at, in the terms of the sampler (F-101).
///
/// Every side is a whole number of pixels, counted in the picture of the whole display, so that
/// the pictures of the area have the size that the area says. The sampler does not ask the system
/// for a part of the display: a part is resampled a little unless it is exactly the pixels of
/// the display, and pictures that are not the pixels of the display are not the same picture
/// when the page moves by whole rows, which is what putting them together takes. It takes a
/// picture of the whole display, as the picture that the area was chosen on was taken, and cuts
/// the area out of that.
struct ScrollSamplingArea: Equatable, Sendable {
    let displayID: CGDirectDisplayID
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
        self.scale = scale
    }

    /// The pixels of the area, copied out of `display`, a picture of the whole display in its own
    /// pixels, as a picture of their own: as many pixels as the area has, none of them changed,
    /// and none of the rest of the display in memory with them. Nil if the area is not inside
    /// `display`, as when the display has other pixels than it had when the area was chosen.
    func cut(from display: CGImage) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: display.width, height: display.height)
        guard bounds.contains(pixelRect), let part = display.cropping(to: pixelRect) else {
            return nil
        }
        // The color space of the picture itself, so that no pixel is converted; sRGB only for a
        // picture whose own space cannot be drawn into.
        var spaces: [CGColorSpace] = []
        if let own = display.colorSpace, own.model == .rgb { spaces.append(own) }
        if let sRGB = CGColorSpace(name: CGColorSpace.sRGB) { spaces.append(sRGB) }
        for space in spaces {
            guard
                let context = CGContext(
                    data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8,
                    bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue)
            else { continue }
            // The pixels are put where they were, replacing what is there, without smoothing.
            context.setBlendMode(.copy)
            context.interpolationQuality = .none
            context.draw(part, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
            return context.makeImage()
        }
        return nil
    }
}
