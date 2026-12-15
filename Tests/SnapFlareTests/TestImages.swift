import CoreGraphics

/// Synthetic images for tests. Nothing here touches the screen or the user's files.
enum TestImages {
    /// An image whose left half is red and right half is blue, so a test can tell whether the
    /// pixels survived a round trip without being flipped or shifted.
    ///
    /// - Parameter displayP3: Use the wide-gamut Display P3 color space instead of sRGB, like a
    ///   screenshot of a modern Mac display.
    static func redBlue(width: Int, height: Int, displayP3: Bool = false) -> CGImage {
        let space = CGColorSpace(name: displayP3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let half = width / 2
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: half, height: height))
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: half, y: 0, width: width - half, height: height))
        return context.makeImage()!
    }

    /// An image of one color, with `clear` made transparent, as the corners of a window are.
    ///
    /// - Parameter clear: The part to take away, in pixels, counted from the bottom left corner
    ///   of the image, as a graphics context counts.
    static func solid(
        width: Int, height: Int, red: CGFloat, green: CGFloat, blue: CGFloat,
        clear: CGRect? = nil
    ) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if let clear {
            context.setBlendMode(.clear)
            context.fill(clear)
        }
        return context.makeImage()!
    }
}
