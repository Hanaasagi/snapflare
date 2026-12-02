import CoreGraphics

/// The color of the veil of the automatic mosaic (F-103): white over a dark picture and black over
/// a light one. A veil is seen as much as it is unlike the picture under it, and a white veil
/// over a white page, which is what most screenshots are, is not seen at all. So the veil has two
/// tones, and the picture says which of them, once, when the editor opens.
enum AutoMosaicVeilTone: Equatable, Sendable {
    /// A white veil, for a dark picture.
    case white
    /// A black veil, for a light one.
    case black

    /// How light a picture is on the whole, from 0 for black to 1 for white, above which it gets
    /// the black veil and at and under which it gets the white one. It is where the two washes
    /// change a picture as much: a wash of strength `a` moves a gray `g` by `a × (1 − g)` towards
    /// white and by `a × g` towards black, and with 0.10 and 0.08 that is the same at `g = 0.10 ÷
    /// (0.10 + 0.08)`, a little over a half.
    static let lightnessThreshold: CGFloat = 0.55

    /// The tone that `picture` calls for.
    init(picture: CGImage) {
        self = Self.lightness(of: picture) > Self.lightnessThreshold ? .black : .white
    }

    /// How light `picture` is on the whole, from 0 to 1: the mean over its pixels of the lightness
    /// that the eye sees in them (the weights of the sRGB primaries), taken in the values that the
    /// pixels have, which are the ones that a veil is mixed into. Where the picture has nothing
    /// the page shows, which is white.
    ///
    /// The mean is taken from the picture drawn at 32 × 32, which CoreGraphics averages. That is
    /// as exact as a thousandth, and it takes 0.5 to 3 ms for a picture of one to two and a half
    /// thousand pixels wide, and some 13 to 18 ms for one of five to six thousand, the first time
    /// (measured on an Apple M4 for F-103).
    static func lightness(of picture: CGImage) -> CGFloat {
        let side = 32
        let bytesPerRow = side * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            let whole = CGRect(x: 0, y: 0, width: side, height: side)
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(whole)
            context.interpolationQuality = .medium
            context.draw(picture, in: whole)
            return true
        }
        // A picture that cannot be measured counts as dark, which gets the veil that there was
        // before there were two.
        guard drawn else { return 0 }

        var total = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            total +=
                0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1])
                + 0.0722 * Double(pixels[index + 2])
        }
        return CGFloat(total / Double(side * side) / 255)
    }

    /// The gray of the veil: 1 for white and 0 for black.
    var gray: CGFloat {
        switch self {
        case .white: 1
        case .black: 0
        }
    }

    /// How strong the wash is over the whole picture. The black veil is weaker than the white
    /// one: over a light page a black veil of the same strength reads as heavier.
    var washAlpha: CGFloat {
        switch self {
        case .white: 0.10
        case .black: 0.08
        }
    }

    /// How strong the band is at its strongest.
    var bandAlpha: CGFloat {
        switch self {
        case .white: 0.30
        case .black: 0.20
        }
    }
}
