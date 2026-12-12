import CoreGraphics

/// What a decoration is in numbers, for one picture (F-005, M10.3): how far the frame reaches
/// beyond the picture, how large the whole is, how round the corners are, how the shadow is
/// drawn. The canvas and the export both go by it, so the margin that the canvas shows is the
/// margin of the image that is saved.
///
/// The margin is whole pixels, because the picture in the saved image is not resampled and has to
/// sit on the pixel grid. The picture and the whole of it are never more than
/// `DecorationGeometry.maximumPixels` pixels: past that the margin is made smaller, as far as it
/// takes, and `isMarginReduced` says so.
struct DecorationLayout: Equatable, Sendable {
    /// Pixels to a point of the screenshot: 2 on a Retina display.
    let scale: CGFloat
    /// The picture that is decorated, in pixels.
    let pictureWidth: Int
    let pictureHeight: Int
    /// What the style asks for, in points.
    let requestedMargin: Int
    /// The margin that is drawn, in whole pixels.
    let marginPixels: Int
    /// The radius of the corners of the picture, in pixels: what the style asks for, and no more
    /// than half the shorter side.
    let cornerRadiusPixels: CGFloat
    /// How strong the shadow is, from 0 to 100.
    let shadowAmount: Int

    /// - Parameters:
    ///   - pictureWidth: The picture in pixels: the crop, or the whole screenshot.
    ///   - scale: Pixels to a point of the screenshot.
    init(style: DecorationStyle, pictureWidth: Int, pictureHeight: Int, scale: CGFloat) {
        let scale = max(scale, 0.01)
        self.scale = scale
        self.pictureWidth = max(pictureWidth, 0)
        self.pictureHeight = max(pictureHeight, 0)
        requestedMargin = style.margin
        let wanted = Int((CGFloat(style.margin) * scale).rounded())
        marginPixels = min(
            wanted,
            DecorationGeometry.largestMargin(
                pictureWidth: self.pictureWidth, pictureHeight: self.pictureHeight))
        cornerRadiusPixels = min(
            CGFloat(style.cornerRadius) * scale,
            CGFloat(min(self.pictureWidth, self.pictureHeight)) / 2)
        shadowAmount = style.shadow
    }

    /// The margin that is drawn, in points.
    var margin: CGFloat { CGFloat(marginPixels) / scale }

    /// Whether the margin is smaller than the style asks for, because the whole would have too
    /// many pixels.
    var isMarginReduced: Bool {
        marginPixels < Int((CGFloat(requestedMargin) * scale).rounded())
    }

    /// The margin that is drawn, in whole points rounded down: what the note says when it is
    /// smaller than asked.
    var reducedMargin: Int { Int(margin.rounded(.down)) }

    /// The whole image, with the margin round the picture, in pixels.
    var frameWidth: Int { pictureWidth + 2 * marginPixels }
    var frameHeight: Int { pictureHeight + 2 * marginPixels }
    var frameSize: CGSize { CGSize(width: frameWidth, height: frameHeight) }

    /// The whole image in the points of the screenshot, given where the picture is in them: the
    /// picture with the margin added on every side.
    func frame(around picture: CGRect) -> CGRect {
        picture.insetBy(dx: -margin, dy: -margin)
    }

    // MARK: The shadow

    /// How far the shadow is moved down, in pixels.
    var shadowOffsetY: CGFloat { DecorationGeometry.shadowOffset(for: shadowAmount) * scale }
    /// The blur radius of the shadow, in pixels. The standard deviation of the blur is half of it.
    var shadowBlur: CGFloat { DecorationGeometry.shadowBlur(for: shadowAmount) * scale }
    /// How dark the shadow is where it is the darkest, from 0 to 1.
    var shadowOpacity: CGFloat { DecorationGeometry.shadowOpacity(for: shadowAmount) }

    /// Whether the margin is smaller than the shadow reaches, so that the edge of the image cuts
    /// a part of it off: what the user sees is that, and the panel says why.
    var isShadowCut: Bool {
        shadowAmount > 0 && margin < DecorationGeometry.shadowReach(for: shadowAmount)
    }
}

/// The rules of the decoration that are arithmetic (F-005, M10.3).
enum DecorationGeometry {
    /// The most pixels the whole image has: the same limit as a scrolling capture.
    static let maximumPixels = ScrollLimits.maximumPixels

    // MARK: Margin

    /// The largest margin, in pixels, with which a picture of `pictureWidth` × `pictureHeight`
    /// pixels and its margin have no more than `maximumPixels` pixels. Zero for a picture that
    /// has that many already.
    static func largestMargin(pictureWidth: Int, pictureHeight: Int) -> Int {
        let width = max(pictureWidth, 0)
        let height = max(pictureHeight, 0)
        // A product that does not fit an `Int` is more than the limit, and must not trap.
        let (pixels, overflows) = width.multipliedReportingOverflow(by: height)
        guard !overflows, pixels < maximumPixels else { return 0 }
        func fits(_ margin: Int) -> Bool {
            (width + 2 * margin) * (height + 2 * margin) <= maximumPixels
        }
        // The positive root of 4m² + 2(w + h)m + (wh − P) = 0, then made exact: the square root is
        // a floating point number.
        let sum = Double(width + height)
        let discriminant = sum * sum - 4 * (Double(width * height) - Double(maximumPixels))
        var margin = max(0, Int(((-sum + discriminant.squareRoot()) / 4).rounded(.down)))
        while !fits(margin), margin > 0 { margin -= 1 }
        while fits(margin + 1) { margin += 1 }
        return margin
    }

    // MARK: Shadow

    /// How far down the shadow is, in points: a fifth of the strength.
    static func shadowOffset(for amount: Int) -> CGFloat { 0.2 * CGFloat(amount) }

    /// The blur radius of the shadow, in points: three fifths of the strength.
    static func shadowBlur(for amount: Int) -> CGFloat { 0.6 * CGFloat(amount) }

    /// How dark the shadow is where it is the darkest: none for strength 0, and from 0.12 to 0.5
    /// as the strength grows.
    static func shadowOpacity(for amount: Int) -> CGFloat {
        amount <= 0 ? 0 : 0.12 + 0.0038 * CGFloat(amount)
    }

    /// How far the shadow reaches beyond the picture at the bottom, in points: the offset and the
    /// blur radius. The margin that is smaller than that cuts the shadow.
    static func shadowReach(for amount: Int) -> CGFloat {
        shadowOffset(for: amount) + shadowBlur(for: amount)
    }

    // MARK: Wallpaper

    /// How many times larger than the wallpaper the whole image is, when the wallpaper is made to
    /// cover it: the larger of the two ratios. Below 1 the wallpaper is made smaller.
    static func enlargement(wallpaper: CGSize, frame: CGSize) -> CGFloat {
        guard wallpaper.width > 0, wallpaper.height > 0 else { return 1 }
        return max(frame.width / wallpaper.width, frame.height / wallpaper.height)
    }

    /// A wallpaper that is made more than this many times larger is blurred instead (F-005,
    /// M10.3, rule 2): drawn that large it would only be a soft picture with no detail, and a
    /// blur looks as if it were meant.
    static let blurEnlargement: CGFloat = 2

    static func usesBlurredWallpaper(enlargement: CGFloat) -> Bool {
        enlargement > blurEnlargement
    }

    /// The radius of the blur of a wallpaper that is enlarged `enlargement` times, in pixels of
    /// the wallpaper: more the larger it is made.
    static func wallpaperBlurRadius(enlargement: CGFloat) -> Int {
        max(1, Int((8 * enlargement).rounded()))
    }

    /// Where the wallpaper is drawn so that it covers `frame` and is in the middle of it: as
    /// large as it takes to cover it, and what is beyond the frame is left off.
    static func wallpaperRect(wallpaper: CGSize, in frame: CGRect) -> CGRect {
        let factor = enlargement(wallpaper: wallpaper, frame: frame.size)
        let size = CGSize(width: wallpaper.width * factor, height: wallpaper.height * factor)
        return CGRect(
            x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width,
            height: size.height)
    }

    // MARK: Gradient

    /// The two ends of the line of a gradient at 135 degrees across `frame`: from the top left
    /// to the bottom right, so that the first color is at the top left corner and the second at
    /// the bottom right one, and the line is as long as the frame is, measured along it.
    static func gradientLine(in frame: CGRect) -> (start: CGPoint, end: CGPoint) {
        let half = (frame.width + frame.height) * 0.5.squareRoot() / 2
        let step = half * 0.5.squareRoot()
        return (
            CGPoint(x: frame.midX - step, y: frame.midY - step),
            CGPoint(x: frame.midX + step, y: frame.midY + step)
        )
    }
}
