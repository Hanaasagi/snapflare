import AppKit

/// Makes, stores and reads the small image the popover draws for each recent screenshot.
/// See F-010 and ADR-015.
enum RecentThumbnail {
    /// The longer side of a thumbnail, in pixels. The large slot of the popover is 330 points
    /// wide at most, which is 660 pixels on a 2x screen; 720 leaves room to spare.
    static let longSide = 720

    /// `image` scaled down so that its longer side is `longSide` pixels, with the same
    /// proportions and the same color profile. An image that is already small enough keeps its
    /// size: nothing is ever scaled up.
    static func make(from image: CGImage) -> CGImage? {
        let longest = max(image.width, image.height)
        guard longest > 0 else { return nil }
        let factor = min(1, CGFloat(longSide) / CGFloat(longest))
        let width = max(1, Int((CGFloat(image.width) * factor).rounded()))
        let height = max(1, Int((CGFloat(image.height) * factor).rounded()))
        return redraw(image, width: width, height: height)
    }

    /// The thumbnail as the bytes of a PNG file, with its color profile.
    static func encode(_ thumbnail: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: thumbnail).representation(using: .png, properties: [:])
    }

    /// The image in a PNG file, or nil when the bytes are not an image. The pixels are decoded
    /// here, once, so that drawing the image later costs no decoding on the main thread.
    static func decode(_ data: Data) -> CGImage? {
        guard let image = NSBitmapImageRep(data: data)?.cgImage else { return nil }
        return redraw(image, width: image.width, height: image.height)
    }

    /// Whether the file at `url` starts like an image. Only its header is read, which is cheap
    /// enough for hundreds of files. A file that is cut off after the header passes here and fails
    /// when it is decoded.
    static func hasImage(at url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        return CGImageSourceGetCount(source) > 0
    }

    /// Draws `image` into a new bitmap of the given size, in the color space of the image when
    /// bitmaps can use it and in sRGB when they cannot.
    private static func redraw(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        let spaces = [image.colorSpace, sRGB].compactMap { $0 }
        for space in spaces {
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return context.makeImage()
        }
        return nil
    }
}
