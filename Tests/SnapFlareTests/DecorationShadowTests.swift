import CoreGraphics
import Testing

@testable import SnapFlare

/// The shadow of a decorated picture (F-005, M10.3, ADR-040), made from synthetic pictures: where
/// it is dark, where it is not, how small the bitmap it is made in is. How it looks on the
/// canvas is for the Previews (L3).
@Suite("DecorationShadow")
struct DecorationShadowTests {
    private static let width = 100
    private static let height = 60
    private static let margin = 40
    private static let offset: CGFloat = 8
    private static let blur: CGFloat = 24

    private func opaque() -> CGImage {
        TestImages.flat(width: Self.width, height: Self.height, red: 1, green: 0, blue: 0)
    }

    /// An opaque picture with a hole in its top left corner: the transparent corner of a window.
    private func withHole() -> CGImage {
        TestImages.drawn(width: Self.width, height: Self.height) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
            context.setBlendMode(.clear)
            context.fill(CGRect(x: 0, y: 0, width: 50, height: 30))
        }
    }

    private func shadow(
        of image: CGImage, cornerRadius: CGFloat = 0, blur: CGFloat = Self.blur,
        offset: CGFloat = Self.offset, margin: Int = Self.margin
    ) throws -> DecorationShadow.Picture {
        try #require(
            DecorationShadow.make(
                from: image, window: CGRect(x: 0, y: 0, width: image.width, height: image.height),
                margin: margin, cornerRadius: cornerRadius, offsetY: offset, blur: blur))
    }

    /// How dark the shadow is at a pixel of the frame, from 0 to 255.
    private func alpha(of shadow: DecorationShadow.Picture, x: Int, y: Int) -> Int {
        let pixels = RenderedImage(shadow.image)
        return Int(pixels.pixel(column: x / shadow.factor, row: y / shadow.factor).alpha)
    }

    // MARK: The bitmap

    @Test("the bitmap is made smaller by as much as the blur and the size of the frame allow")
    func factor() {
        // A blur of 24 pixels has a deviation of 12, and that is 3 pixels to a step of 4.
        #expect(DecorationShadow.factor(frameWidth: 896, frameHeight: 596, blur: 24) == 4)
        #expect(DecorationShadow.factor(frameWidth: 896, frameHeight: 596, blur: 0) == 1)
        #expect(DecorationShadow.factor(frameWidth: 896, frameHeight: 596, blur: 5) == 1)
        #expect(DecorationShadow.factor(frameWidth: 896, frameHeight: 596, blur: 120) == 20)
        // Past four million pixels the area asks for more than the blur does.
        #expect(DecorationShadow.factor(frameWidth: 10_000, frameHeight: 8_000, blur: 24) == 5)
        #expect(DecorationShadow.factor(frameWidth: 2_000, frameHeight: 2_000, blur: 24) == 4)
    }

    @Test("the bitmap never has more than four million pixels, for any frame up to the limit")
    func bitmapIsSmall() {
        for (width, height) in [(8_944, 8_944), (10_000, 8_000), (40_000, 2_000), (500, 160_000)] {
            let factor = DecorationShadow.factor(frameWidth: width, frameHeight: height, blur: 24)
            let small = ((width + factor - 1) / factor) * ((height + factor - 1) / factor)
            #expect(
                small <= DecorationShadow.workPixels + (width + height) / factor + 1,
                "\(width) × \(height)")
        }
    }

    @Test("the shadow covers the frame, a pixel of it standing for as many as the factor says")
    func size() throws {
        let shadow = try shadow(of: opaque())
        let frameWidth = Self.width + 2 * Self.margin
        let frameHeight = Self.height + 2 * Self.margin
        #expect(
            shadow.factor
                == DecorationShadow.factor(
                    frameWidth: frameWidth, frameHeight: frameHeight, blur: Self.blur))
        #expect(shadow.image.width == (frameWidth + shadow.factor - 1) / shadow.factor)
        #expect(shadow.image.height == (frameHeight + shadow.factor - 1) / shadow.factor)
    }

    // MARK: Where it is dark

    @Test("it is dark under the picture, and gone at the edge of the frame")
    func darkInsideAndGoneOutside() throws {
        let shadow = try shadow(of: opaque())
        let middle = alpha(
            of: shadow, x: Self.margin + Self.width / 2, y: Self.margin + Self.height / 2)
        #expect(middle > 200, "\(middle)")
        #expect(alpha(of: shadow, x: 0, y: 0) < 6)
        #expect(alpha(of: shadow, x: 179, y: 0) < 6)
    }

    @Test("it is moved down: more of it under the picture than over it")
    func movedDown() throws {
        let shadow = try shadow(of: opaque())
        let x = Self.margin + Self.width / 2
        let below = alpha(of: shadow, x: x, y: Self.margin + Self.height + 4)
        let above = alpha(of: shadow, x: x, y: Self.margin - 4)
        #expect(below > above + 30, "below \(below), above \(above)")
    }

    @Test("with no offset it is the same over the picture as under it, and at the sides")
    func notMoved() throws {
        let shadow = try shadow(of: opaque(), offset: 0)
        let x = Self.margin + Self.width / 2
        let y = Self.margin + Self.height / 2
        // The same number of its own pixels, four frame pixels each, away from the edges.
        let below = alpha(of: shadow, x: x, y: Self.margin + Self.height + 8)
        let above = alpha(of: shadow, x: x, y: Self.margin - 12)
        let left = alpha(of: shadow, x: Self.margin - 12, y: y)
        let right = alpha(of: shadow, x: Self.margin + Self.width + 8, y: y)
        #expect(abs(below - above) <= 6, "below \(below), above \(above)")
        #expect(abs(left - right) <= 6, "left \(left), right \(right)")
    }

    @Test("it follows the outline of the picture: where the picture is transparent it is lighter")
    func followsTheOutline() throws {
        let whole = try shadow(of: opaque())
        let cut = try shadow(of: withHole())
        // The middle of the hole, which is the top left corner of the picture.
        let x = Self.margin + 25
        let y = Self.margin + 15 + Int(Self.offset)
        let full = alpha(of: whole, x: x, y: y)
        let hollow = alpha(of: cut, x: x, y: y)
        #expect(full - hollow > 60, "with the corner \(full), without it \(hollow)")
        // Far from the hole it is the same shadow.
        let far = alpha(of: whole, x: Self.margin + 80, y: Self.margin + 50)
        let farToo = alpha(of: cut, x: Self.margin + 80, y: Self.margin + 50)
        #expect(abs(far - farToo) <= 6)
    }

    @Test(
        "it follows the rounded corners the decoration cuts: lighter at the corner of the picture"
    )
    func followsTheCorners() throws {
        let square = try shadow(of: opaque(), cornerRadius: 0)
        let round = try shadow(of: opaque(), cornerRadius: 30)
        let x = Self.margin + 2
        let y = Self.margin + Int(Self.offset) + 2
        let sharp = alpha(of: square, x: x, y: y)
        let rounded = alpha(of: round, x: x, y: y)
        #expect(sharp - rounded > 12, "square \(sharp), rounded \(rounded)")
    }

    @Test("more blur spreads it further from the picture")
    func moreBlurReachesFurther() throws {
        let tight = try shadow(of: opaque(), blur: 8, offset: 0)
        let wide = try shadow(of: opaque(), blur: 36, offset: 0)
        let x = Self.margin + Self.width / 2
        let y = Self.margin + Self.height + 14
        #expect(alpha(of: wide, x: x, y: y) > alpha(of: tight, x: x, y: y) + 20)
    }

    // MARK: What it cannot be made of

    @Test("a part that is not in the screenshot has no shadow")
    func noPart() {
        let image = opaque()
        #expect(
            DecorationShadow.make(
                from: image, window: .zero, margin: 10, cornerRadius: 0, offsetY: 0, blur: 10)
                == nil)
        #expect(
            DecorationShadow.make(
                from: image, window: CGRect(x: 500, y: 500, width: 10, height: 10), margin: 10,
                cornerRadius: 0, offsetY: 0, blur: 10) == nil)
    }

    @Test("a part of the screenshot has the shadow of that part")
    func part() throws {
        let image = opaque()
        let shadow = try #require(
            DecorationShadow.make(
                from: image, window: CGRect(x: 10, y: 10, width: 40, height: 20), margin: 20,
                cornerRadius: 0, offsetY: 0, blur: 8))
        #expect(shadow.image.width == (40 + 40 + shadow.factor - 1) / shadow.factor)
        #expect(shadow.image.height == (20 + 40 + shadow.factor - 1) / shadow.factor)
    }

    @Test("a large picture gets its shadow in about as long as a small one: the bitmap is small")
    func largePicture() throws {
        let large = TestImages.flat(width: 3_000, height: 2_000, red: 0, green: 1, blue: 0)
        let shadow = try #require(
            DecorationShadow.make(
                from: large, window: CGRect(x: 0, y: 0, width: 3_000, height: 2_000), margin: 96,
                cornerRadius: 24, offsetY: 16, blur: 48))
        #expect(shadow.image.width * shadow.image.height <= DecorationShadow.workPixels)
        #expect(shadow.factor >= 8)
    }
}
