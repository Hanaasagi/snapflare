import CoreGraphics

/// The shadow of a picture in a decoration (F-005, M10.3, ADR-040): black where the picture is,
/// as opaque as the picture is there, blurred, and moved down. It follows the outline of the
/// picture and not its box, so the transparent corners of a window screenshot have no shadow of
/// their own, and the corners the decoration rounds are rounded in it too.
///
/// It is made in a small bitmap and drawn large: a blur wide enough to be a shadow makes no
/// difference to the eye whether it is made on every pixel or on every few, and the small bitmap
/// takes the same few milliseconds for a picture of any size, where one the size of the picture
/// would be hundreds of megabytes for the largest ones.
enum DecorationShadow {
    /// A shadow, the picture of it and how many pixels of the frame one pixel of it stands for.
    /// It covers the frame from its top left corner, and reaches up to `factor - 1` pixels past
    /// its bottom and right edges.
    struct Picture: Sendable {
        let image: CGImage
        let factor: Int
    }

    /// The most pixels the bitmap the shadow is made in has.
    static let workPixels = 4_000_000

    /// How many pixels of the frame go into one pixel of the small bitmap: enough that the blur
    /// is a few pixels wide in it, and enough that it is no more than `workPixels` large.
    static func factor(frameWidth: Int, frameHeight: Int, blur: CGFloat) -> Int {
        let bySigma = max(1, Int(blur / 2 / 3))
        let byArea = Int(
            (Double(frameWidth) * Double(frameHeight) / Double(workPixels)).squareRoot()
                .rounded(.up))
        return max(1, bySigma, byArea)
    }

    /// The shadow of the part `window` of `screenshot`, for a frame that has `margin` pixels all
    /// round that part. Everything is in pixels.
    ///
    /// - Parameters:
    ///   - window: The part of the screenshot that is the picture, inside the screenshot.
    ///   - margin: How far the picture is from the edge of the frame.
    ///   - cornerRadius: The radius of the corners the picture is cut to.
    ///   - offsetY: How far down the shadow is moved.
    ///   - blur: The blur radius, which is twice the standard deviation of the blur.
    /// - Returns: Nil when the bitmap cannot be made.
    static func make(
        from screenshot: CGImage, window: CGRect, margin: Int, cornerRadius: CGFloat,
        offsetY: CGFloat, blur: CGFloat
    ) -> Picture? {
        guard let picture = screenshot.cropping(to: window), picture.width > 0, picture.height > 0
        else { return nil }
        let frameWidth = picture.width + 2 * margin
        let frameHeight = picture.height + 2 * margin
        let factor = Self.factor(frameWidth: frameWidth, frameHeight: frameHeight, blur: blur)
        let width = (frameWidth + factor - 1) / factor
        let height = (frameHeight + factor - 1) / factor
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        // Pixels of the frame, counted from its top left, whatever the size of the bitmap is.
        context.interpolationQuality = .medium
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1 / CGFloat(factor), y: -1 / CGFloat(factor))
        let rect = CGRect(
            x: CGFloat(margin), y: CGFloat(margin) + offsetY, width: CGFloat(picture.width),
            height: CGFloat(picture.height))
        let radius = min(max(cornerRadius, 0), min(rect.width, rect.height) / 2)
        context.saveGState()
        context.addPath(
            CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        // The picture is upright, and the context is turned over.
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(picture, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()

        // Black, as opaque as what was drawn is.
        context.setBlendMode(.sourceIn)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: frameWidth, height: frameHeight))
        guard let small = context.makeImage() else { return nil }

        let reach = max(1, Int((blur / 2 / CGFloat(factor) * 6.0.squareRoot()).rounded()))
        guard let blurred = MosaicPicture.convolved(small, kernelWidth: 2 * reach + 1) else {
            return nil
        }
        return Picture(image: blurred, factor: factor)
    }
}
