import CoreGraphics
import Testing

@testable import SnapFlare

/// The arithmetic of the decoration (F-005, M10.3): how much room the margin takes, what the
/// pixel limit does to it, how the shadow, the gradient and the wallpaper are laid out. Nothing
/// here draws.
@Suite("DecorationGeometry")
struct DecorationGeometryTests {
    private static let cap = DecorationGeometry.maximumPixels

    // MARK: The largest margin

    @Test("the limit on the pixels of the image is the one of a scrolling capture, 80 million")
    func theCap() {
        #expect(DecorationGeometry.maximumPixels == 80_000_000)
        #expect(DecorationGeometry.maximumPixels == ScrollLimits.maximumPixels)
    }

    private struct Picture: CustomTestStringConvertible {
        let width: Int
        let height: Int

        var testDescription: String { "\(width) × \(height)" }
    }

    private static let pictures = [
        Picture(width: 1, height: 1), Picture(width: 640, height: 480),
        Picture(width: 3024, height: 1964), Picture(width: 6048, height: 3928),
        Picture(width: 8000, height: 9000), Picture(width: 600, height: 60_000),
        Picture(width: 40_000, height: 1_900), Picture(width: 8943, height: 8943),
    ]

    @Test(
        "the largest margin is the one with which the whole has no more pixels than the limit, and one more has more",
        arguments: pictures)
    private func largestMargin(picture: Picture) {
        let margin = DecorationGeometry.largestMargin(
            pictureWidth: picture.width, pictureHeight: picture.height)
        func pixels(_ margin: Int) -> Int {
            (picture.width + 2 * margin) * (picture.height + 2 * margin)
        }
        #expect(margin >= 0)
        #expect(pixels(margin) <= Self.cap || margin == 0)
        #expect(pixels(margin + 1) > Self.cap)
    }

    @Test("a margin that makes exactly the limit is allowed, and the one more is not")
    func marginThatMakesExactlyTheLimit() {
        // 6000 × 8000 with a margin of 1000 on each side is 8000 × 10 000: exactly 80 million.
        #expect(
            DecorationGeometry.largestMargin(pictureWidth: 6_000, pictureHeight: 8_000) == 1_000)
        #expect(
            DecorationGeometry.largestMargin(pictureWidth: 6_001, pictureHeight: 8_000) == 999)
    }

    @Test("a picture that has the limit or more has no room for a margin")
    func noRoomLeft() {
        #expect(DecorationGeometry.largestMargin(pictureWidth: 8000, pictureHeight: 10_000) == 0)
        #expect(DecorationGeometry.largestMargin(pictureWidth: 20_000, pictureHeight: 5_000) == 0)
        #expect(DecorationGeometry.largestMargin(pictureWidth: 8943, pictureHeight: 8943) == 0)
    }

    @Test("a product that does not fit an Int is more than the limit, and does not trap")
    func productThatOverflows() {
        #expect(DecorationGeometry.largestMargin(pictureWidth: Int.max, pictureHeight: 2) == 0)
        #expect(DecorationGeometry.largestMargin(pictureWidth: 3, pictureHeight: Int.max) == 0)
        #expect(
            DecorationGeometry.largestMargin(pictureWidth: Int.max, pictureHeight: Int.max) == 0)
    }

    @Test("a picture of nothing has the margin that fills the limit by itself, and no more")
    func emptyPicture() {
        #expect(DecorationGeometry.largestMargin(pictureWidth: 0, pictureHeight: 0) == 4472)
        #expect(DecorationGeometry.largestMargin(pictureWidth: -5, pictureHeight: -5) == 4472)
    }

    // MARK: The layout of a picture

    private func layout(
        _ style: DecorationStyle = DecorationStyle(), width: Int = 800, height: Int = 500,
        scale: CGFloat = 1
    ) -> DecorationLayout {
        DecorationLayout(
            style: style, pictureWidth: width, pictureHeight: height, scale: scale)
    }

    @Test("at one pixel to a point the margin is as many pixels as the style says")
    func marginAtScaleOne() {
        let layout = layout()
        #expect(layout.marginPixels == 48)
        #expect(layout.margin == 48)
        #expect(layout.frameWidth == 896 && layout.frameHeight == 596)
        #expect(layout.frameSize == CGSize(width: 896, height: 596))
        #expect(!layout.isMarginReduced)
        #expect(layout.reducedMargin == 48)
    }

    @Test("on a Retina screenshot the margin is the same in points and twice as many pixels")
    func marginAtScaleTwo() {
        let layout = layout(width: 1600, height: 1000, scale: 2)
        #expect(layout.marginPixels == 96)
        #expect(layout.margin == 48)
        #expect(layout.frameSize == CGSize(width: 1792, height: 1192))
        #expect(!layout.isMarginReduced)
    }

    @Test(
        "a margin that is not whole pixels is rounded to them, so that the picture is on the grid"
    )
    func marginIsWholePixels() {
        let layout = layout(DecorationStyle(margin: 5), scale: 1.5)
        #expect(layout.marginPixels == 8)
        #expect(layout.margin == 8 / 1.5)
        #expect(!layout.isMarginReduced)
    }

    @Test("with no margin the frame is the picture")
    func noMargin() {
        let layout = layout(DecorationStyle(margin: 0))
        #expect(layout.marginPixels == 0)
        #expect(layout.frameSize == CGSize(width: 800, height: 500))
    }

    @Test("a margin that would make the image too large is made smaller, and says so")
    func marginReduced() {
        let layout = layout(width: 10_400, height: 7_600, scale: 2)
        #expect(layout.isMarginReduced)
        #expect(layout.marginPixels < 96)
        #expect(
            layout.marginPixels
                == DecorationGeometry.largestMargin(pictureWidth: 10_400, pictureHeight: 7_600))
        #expect(layout.frameWidth * layout.frameHeight <= Self.cap)
        #expect(layout.requestedMargin == 48)
        #expect(layout.reducedMargin == Int((CGFloat(layout.marginPixels) / 2).rounded(.down)))
        #expect(layout.reducedMargin < 48)
    }

    @Test("a reduced margin that is half a point is told in whole points, rounded down")
    func reducedMarginIsToldRoundedDown() {
        // 8000 × 9000 pixels leave room for a margin of 229 pixels: 114.5 points on a Retina
        // screenshot. The note says 114, which is true; 115 would be more than there is.
        let layout = layout(
            DecorationStyle(margin: 160), width: 8_000, height: 9_000, scale: 2)
        #expect(layout.marginPixels == 229)
        #expect(layout.isMarginReduced)
        #expect(layout.reducedMargin == 114)
    }

    @Test("a picture that has the limit already is not decorated with a margin, and says so")
    func pictureAtTheLimit() {
        let layout = layout(width: 8_000, height: 10_000)
        #expect(layout.marginPixels == 0)
        #expect(layout.isMarginReduced)
        #expect(layout.reducedMargin == 0)
    }

    @Test("with no margin asked for, a very large picture is not said to be reduced")
    func noMarginIsNotReduced() {
        let layout = layout(DecorationStyle(margin: 0), width: 9_000, height: 9_000)
        #expect(layout.marginPixels == 0)
        #expect(!layout.isMarginReduced)
    }

    @Test("the frame is the picture with the margin added on each side, in points")
    func frameAroundPicture() {
        let picture = CGRect(x: 10, y: 20, width: 100, height: 50)
        #expect(
            layout(DecorationStyle(margin: 8)).frame(around: picture)
                == CGRect(x: 2, y: 12, width: 116, height: 66))
        #expect(
            layout(DecorationStyle(margin: 8), scale: 2).frame(around: picture)
                == CGRect(x: 2, y: 12, width: 116, height: 66))
    }

    // MARK: The corners

    @Test("the corners are as round as the style says, in pixels")
    func cornerRadius() {
        #expect(layout().cornerRadiusPixels == 12)
        #expect(layout(width: 1600, height: 1000, scale: 2).cornerRadiusPixels == 24)
        #expect(layout(DecorationStyle(cornerRadius: 0)).cornerRadiusPixels == 0)
        #expect(layout(DecorationStyle(cornerRadius: 32)).cornerRadiusPixels == 32)
    }

    @Test("the corners are never more than half of the shorter side")
    func cornerRadiusIsCut() {
        #expect(
            layout(DecorationStyle(cornerRadius: 32), width: 40, height: 30).cornerRadiusPixels
                == 15)
        #expect(
            layout(DecorationStyle(cornerRadius: 32), width: 20, height: 400).cornerRadiusPixels
                == 10)
        #expect(
            layout(DecorationStyle(cornerRadius: 32), width: 64, height: 64).cornerRadiusPixels
                == 32)
    }

    // MARK: The shadow

    @Test("the shadow is moved down a fifth of its strength, blurred three fifths of it")
    func shadowNumbers() {
        #expect(DecorationGeometry.shadowOffset(for: 40) == 8)
        #expect(DecorationGeometry.shadowBlur(for: 40) == 24)
        #expect(DecorationGeometry.shadowOffset(for: 100) == 20)
        #expect(DecorationGeometry.shadowBlur(for: 100) == 60)
        #expect(DecorationGeometry.shadowOffset(for: 0) == 0)
        #expect(DecorationGeometry.shadowBlur(for: 0) == 0)
    }

    @Test("the shadow is as dark as 0.12 and 0.0038 for each step say, and none for none")
    func shadowOpacity() {
        #expect(DecorationGeometry.shadowOpacity(for: 0) == 0)
        #expect(abs(DecorationGeometry.shadowOpacity(for: 1) - 0.1238) < 1e-9)
        #expect(abs(DecorationGeometry.shadowOpacity(for: 40) - 0.272) < 1e-9)
        #expect(abs(DecorationGeometry.shadowOpacity(for: 100) - 0.5) < 1e-9)
    }

    @Test("the shadow of the layout is in pixels: the offset and the blur grow with the scale")
    func shadowInPixels() {
        let one = layout()
        #expect(one.shadowOffsetY == 8)
        #expect(one.shadowBlur == 24)
        #expect(abs(one.shadowOpacity - 0.272) < 1e-9)
        let two = layout(width: 1600, height: 1000, scale: 2)
        #expect(two.shadowOffsetY == 16)
        #expect(two.shadowBlur == 48)
        #expect(abs(two.shadowOpacity - 0.272) < 1e-9)
    }

    @Test("the shadow reaches as far as its offset and its blur")
    func shadowReach() {
        #expect(DecorationGeometry.shadowReach(for: 40) == 32)
        #expect(DecorationGeometry.shadowReach(for: 100) == 80)
        #expect(DecorationGeometry.shadowReach(for: 0) == 0)
    }

    @Test("a margin that is less than the shadow reaches cuts it, and no shadow is never cut")
    func shadowCut() {
        #expect(!layout(DecorationStyle(margin: 48, shadow: 40)).isShadowCut)
        #expect(!layout(DecorationStyle(margin: 32, shadow: 40)).isShadowCut)
        #expect(layout(DecorationStyle(margin: 31, shadow: 40)).isShadowCut)
        #expect(layout(DecorationStyle(margin: 0, shadow: 1)).isShadowCut)
        #expect(!layout(DecorationStyle(margin: 0, shadow: 0)).isShadowCut)
        #expect(layout(DecorationStyle(margin: 79, shadow: 100)).isShadowCut)
        #expect(!layout(DecorationStyle(margin: 80, shadow: 100)).isShadowCut)
    }

    // MARK: The gradient

    @Test("the line of a gradient on a square goes from corner to corner")
    func gradientOnASquare() {
        let line = DecorationGeometry.gradientLine(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(abs(line.start.x) < 1e-9 && abs(line.start.y) < 1e-9)
        #expect(abs(line.end.x - 100) < 1e-9 && abs(line.end.y - 100) < 1e-9)
    }

    @Test("the line of a gradient on a wide frame is at 135 degrees through the middle of it")
    func gradientOnAWideFrame() {
        let frame = CGRect(x: 10, y: 20, width: 300, height: 100)
        let line = DecorationGeometry.gradientLine(in: frame)
        #expect(abs(line.start.x - 60) < 1e-9 && abs(line.start.y + 30) < 1e-9)
        #expect(abs(line.end.x - 260) < 1e-9 && abs(line.end.y - 170) < 1e-9)
        // The middle of the frame is the middle of the line, and the line is at 45 degrees on
        // the screen.
        #expect(abs((line.start.x + line.end.x) / 2 - frame.midX) < 1e-9)
        #expect(abs((line.start.y + line.end.y) / 2 - frame.midY) < 1e-9)
        #expect(abs((line.end.x - line.start.x) - (line.end.y - line.start.y)) < 1e-9)
    }

    // MARK: The wallpaper

    @Test("the wallpaper is made as large as it takes to cover the frame")
    func enlargement() {
        let wallpaper = CGSize(width: 800, height: 400)
        func enlargement(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
            DecorationGeometry.enlargement(
                wallpaper: wallpaper, frame: CGSize(width: width, height: height))
        }
        #expect(enlargement(200, 200) == 0.5)
        #expect(enlargement(2000, 100) == 2.5)
        #expect(enlargement(800, 1200) == 3)
        #expect(
            DecorationGeometry.enlargement(wallpaper: .zero, frame: CGSize(width: 10, height: 10))
                == 1)
    }

    @Test("a wallpaper made more than twice as large is blurred, one made exactly twice is not")
    func blurThreshold() {
        #expect(DecorationGeometry.blurEnlargement == 2)
        #expect(!DecorationGeometry.usesBlurredWallpaper(enlargement: 0.4))
        #expect(!DecorationGeometry.usesBlurredWallpaper(enlargement: 2))
        #expect(DecorationGeometry.usesBlurredWallpaper(enlargement: 2.01))
    }

    @Test("the blur grows with the enlargement, and is at least one pixel")
    func blurRadius() {
        #expect(DecorationGeometry.wallpaperBlurRadius(enlargement: 3) == 24)
        #expect(DecorationGeometry.wallpaperBlurRadius(enlargement: 6) == 48)
        #expect(DecorationGeometry.wallpaperBlurRadius(enlargement: 0.01) == 1)
    }

    @Test("the wallpaper is in the middle of the frame, with what does not fit cut off")
    func wallpaperRect() {
        #expect(
            DecorationGeometry.wallpaperRect(
                wallpaper: CGSize(width: 800, height: 400),
                in: CGRect(x: 0, y: 0, width: 200, height: 200))
                == CGRect(x: -100, y: 0, width: 400, height: 200))
        #expect(
            DecorationGeometry.wallpaperRect(
                wallpaper: CGSize(width: 100, height: 50),
                in: CGRect(x: 10, y: 20, width: 400, height: 400))
                == CGRect(x: -190, y: 20, width: 800, height: 400))
    }
}
