import CoreGraphics

/// How much the picture is dimmed under the veil of the automatic mosaic (F-103). The veil is
/// white over every picture. A white veil is seen as much as it is lighter than the picture under
/// it, and over a white page, which is what most screenshots are, it is not seen at all. So over
/// a light picture the picture is dimmed a little while the veil is on, as much as it takes for
/// the band to stand out and no more, and the picture says how much, once, when the editor opens.
///
/// The dimming is a layer of black that lies on the white wash and under the band, so that what
/// the band is seen against is the picture with the wash on it and dimmed: that is the ground.
struct AutoMosaicVeilDim: Equatable, Sendable {
    /// The strength of the black, from 0 (no dimming) to `maximum`.
    let amount: CGFloat

    /// No dimming: for a picture that the white veil is seen over as it is.
    static let none = AutoMosaicVeilDim(amount: 0)

    /// How far above the ground the band stands at its strongest, as a share of the range from
    /// black to white: 0.06, which is 15 of the 255 levels of a channel. It is what a soft band
    /// that moves needs to be seen and to be seen at once (a starting point: L4 says whether it
    /// is enough). Over a dark picture the band stands much farther above it.
    static let visibleStep: CGFloat = 0.06

    /// The lightest that the ground may be and the band still stand `visibleStep` above it. At its
    /// strongest the band, of strength `a`, turns a ground `g` into `g + a × (1 − g)`, which is
    /// `a × (1 − g)` above it; so the ground is at most `1 − visibleStep ÷ a`, which is 0.8.
    static let lightestGround: CGFloat = 1 - visibleStep / AutoMosaicVeilView.bandAlpha

    /// The most that any picture is dimmed: the dimming that a white one gets, whose ground is
    /// white, 0.2.
    static let maximum: CGFloat = 1 - lightestGround

    init(amount: CGFloat) {
        self.amount = amount
    }

    /// The dimming that `picture` calls for.
    init(picture: CGImage) {
        self.init(amount: Self.amount(forLightness: Self.lightness(of: picture)))
    }

    /// The dimming for a picture whose light end is `lightness` (0 for black to 1 for white): 0
    /// where the ground, which is the picture with the wash on it, is not lighter than
    /// `lightestGround` anyway, and else what takes it down to that.
    static func amount(forLightness lightness: CGFloat) -> CGFloat {
        let wash = AutoMosaicVeilView.washAlpha
        let ground = wash + (1 - wash) * lightness
        guard ground > lightestGround else { return 0 }
        return 1 - lightestGround / ground
    }

    /// How light the light end of `picture` is, from 0 to 1: the lightness that a tenth of the
    /// picture is above. The band is not seen where the picture is light, so it is the light part
    /// that decides, not the mean: a page that is white but for a dark side bar needs the dimming
    /// as much as a white page does. The lightness is what the eye sees in a pixel (the weights of
    /// the sRGB primaries), taken in the values that the pixels have, which are the ones that a
    /// veil is mixed into. Where the picture has nothing the page shows, which is white.
    ///
    /// It is taken from the picture drawn at 32 × 32, which CoreGraphics averages: as exact as a
    /// thousandth, and it takes 0.5 to 3 ms for a picture of one to two and a half thousand pixels
    /// wide, and some 13 to 18 ms for one of five to six thousand, the first time (measured on an
    /// Apple M4 for F-103).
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
        // A picture that cannot be measured counts as dark, which is not dimmed.
        guard drawn else { return 0 }

        var cells: [Double] = []
        cells.reserveCapacity(side * side)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            cells.append(
                0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1])
                    + 0.0722 * Double(pixels[index + 2]))
        }
        cells.sort()
        // Of the 1,024 cells, the one that 102 are above.
        return CGFloat(cells[cells.count * 9 / 10] / 255)
    }
}
