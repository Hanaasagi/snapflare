import CoreGraphics

/// Samples a square patch of pixels from a frozen display, centered on the cursor (F-021).
///
/// The patch is a `cellCount × cellCount` pixel image intended for nearest-neighbor display: at
/// about 5 pt per cell the well is `cellCount × 5` points wide and tall, and each cell maps to
/// exactly one device pixel of the original display.
enum PixelSampler {
    /// The number of pixel cells across (and down) the magnifier well.
    /// 27 cells in a 133 pt well → ≈ 5 pt per cell (≈ 10× zoom on a 2× Retina display).
    static let cellCount = 27

    /// A pixel sample from a frozen display.
    struct Sample: Sendable {
        /// A `cellCount × cellCount` pixel image for nearest-neighbor display in the well.
        /// The image uses the same internal orientation as the source image, so it may be set
        /// directly as a `CALayer`'s `contents`.
        let patch: CGImage
        /// The sRGB color of the center pixel (the pixel directly under the cursor).
        let centerColor: CGColor
        /// x coordinate of the cursor in device pixels, counted from the left edge of the display.
        let deviceX: Int
        /// y coordinate of the cursor in device pixels, counted from the top edge of the display
        /// (y grows down), consistent with `SelectionGeometry.cropRect`.
        let deviceY: Int
    }

    /// Samples `cellCount × cellCount` pixels from `image` around `cursor`.
    ///
    /// The cursor coordinates near a display edge are clamped so there is always a full patch:
    /// the view at the edge shows slightly shifted content rather than a partial well.
    ///
    /// - Parameters:
    ///   - cursor: Cursor position in AppKit global coordinates (y grows up).
    ///   - display: The display frame in AppKit global coordinates.
    ///   - image: The frozen picture of `display`, captured at `scale` pixels per point.
    ///   - scale: Pixels per point of `image`.
    static func sample(
        at cursor: CGPoint, in display: CGRect, from image: CGImage, scale: CGFloat
    ) -> Sample {
        let n = cellCount
        let half = n / 2  // 13 for cellCount = 27

        // Convert cursor to image pixel coordinates: origin at the top-left of the image, y grows
        // down — the same convention as `SelectionGeometry.cropRect`.
        let rawCX = Int(((cursor.x - display.minX) * scale).rounded())
        let rawCY = Int(((display.maxY - cursor.y) * scale).rounded())

        // Clamp the patch center so the patch always fits within the image; near an edge the
        // patch shifts inward. Guard against images smaller than cellCount × cellCount.
        let maxCX = Swift.max(0, image.width - 1 - half)
        let maxCY = Swift.max(0, image.height - 1 - half)
        let minCX = Swift.min(half, maxCX)
        let minCY = Swift.min(half, maxCY)
        let cx = rawCX.clamped(to: minCX...maxCX)
        let cy = rawCY.clamped(to: minCY...maxCY)

        // The unclipped device-pixel coordinates, for display.
        let deviceX = rawCX.clamped(to: 0...(Swift.max(0, image.width - 1)))
        let deviceY = rawCY.clamped(to: 0...(Swift.max(0, image.height - 1)))

        let patchX = Swift.max(0, cx - half)
        let patchY = Swift.max(0, cy - half)
        let patchW = Swift.min(n, image.width - patchX)
        let patchH = Swift.min(n, image.height - patchY)
        let patchRect = CGRect(x: patchX, y: patchY, width: patchW, height: patchH)
        let patch: CGImage
        if patchW > 0 && patchH > 0 {
            patch = image.cropping(to: patchRect) ?? makeEmptyPatch(n: n)
        } else {
            patch = makeEmptyPatch(n: n)
        }

        let centerColor = sampleColor(at: cx, y: cy, in: image)
        return Sample(patch: patch, centerColor: centerColor, deviceX: deviceX, deviceY: deviceY)
    }

    /// The average relative luminance (0…1) of the pixels in `cropRect`, which is in image pixel
    /// coordinates with the origin at the top left. Returns 0.5 when the crop or the 1×1 downsample
    /// cannot be made, a neutral value that keeps the caller's default style.
    static func averageLuminance(of image: CGImage, in cropRect: CGRect) -> CGFloat {
        guard
            let region = image.cropping(to: cropRect),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return 0.5 }
        ctx.draw(region, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = ctx.data else { return 0.5 }
        let p = data.assumingMemoryBound(to: UInt8.self)
        let r = CGFloat(p[0]) / 255
        let g = CGFloat(p[1]) / 255
        let b = CGFloat(p[2]) / 255
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    // MARK: - Helpers

    /// Reads one pixel from `image` at top-left coordinates `(x, y)`.
    private static func sampleColor(at x: Int, y: Int, in image: CGImage) -> CGColor {
        guard
            let pixelCrop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return CGColor(red: 0, green: 0, blue: 0, alpha: 1) }

        // Drawing a 1×1 image into a 1×1 context: orientation does not matter for the value.
        ctx.draw(pixelCrop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = ctx.data else { return CGColor(red: 0, green: 0, blue: 0, alpha: 1) }

        let p = data.assumingMemoryBound(to: UInt8.self)
        let alpha = CGFloat(p[3]) / 255
        guard alpha > 0 else { return CGColor(red: 0, green: 0, blue: 0, alpha: 1) }
        // Unpremultiply.
        let r = CGFloat(p[0]) / 255 / alpha
        let g = CGFloat(p[1]) / 255 / alpha
        let b = CGFloat(p[2]) / 255 / alpha
        return CGColor(colorSpace: space, components: [r, g, b, alpha])
            ?? CGColor(red: 0, green: 0, blue: 0, alpha: 1)
    }

    private static func makeEmptyPatch(n: Int) -> CGImage {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
                data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            // Last-resort fallback: nothing drawn; just return a 1×1 black image.
            let fallback = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return fallback.makeImage()!
        }
        ctx.setFillColor(CGColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
        return ctx.makeImage()!
    }
}

extension Int {
    fileprivate func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
