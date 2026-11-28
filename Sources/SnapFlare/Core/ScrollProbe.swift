import CoreGraphics

/// A frame of a scrolling capture, reduced to what the search for the scroll distance needs:
/// gray values, a row for every row of the frame and a few columns.
///
/// The frame is only made narrower. Every row keeps its own pixels, so a row of the page that is
/// at a different place in another frame gives exactly the same row of numbers there, and the
/// distance between two frames is a whole number of rows.
struct ScrollProbe: Sendable {
    /// The most columns a probe has.
    static let columnCount = 96

    /// The width of the strip at the right edge of the frame that is left out, at most. A scroll
    /// bar that moves with the page would otherwise look like a part of the page that is not
    /// where it was.
    static let edgeMargin = 32

    let width: Int
    let height: Int
    /// `height` rows of `width` gray values, the top row first.
    let pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height, "A probe needs a number for every pixel")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// The probe of `image`; nil if the frame has no pixels to look at.
    init?(_ image: CGImage) {
        let margin = min(Self.edgeMargin, image.width / 8)
        let usable = image.width - margin
        let columns = min(Self.columnCount, usable)
        let height = image.height
        guard columns > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: columns * height)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard
                let context = CGContext(
                    data: raw.baseAddress, width: columns, height: height, bitsPerComponent: 8,
                    bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            // The frame is drawn so wide that its usable part fills the probe and the margin is
            // beyond its edge. Drawing the whole frame is much faster than cutting the margin off
            // first, and the smoothing of `.low` does not take anything from beyond the edge.
            context.interpolationQuality = .low
            let scale = CGFloat(columns) / CGFloat(usable)
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: CGFloat(image.width) * scale, height: CGFloat(height))
            )
            return true
        }
        guard drawn else { return nil }
        self.init(width: columns, height: height, pixels: pixels)
    }

    /// The numbers of one row.
    func row(_ index: Int) -> ArraySlice<UInt8> {
        pixels[index * width..<(index + 1) * width]
    }
}
