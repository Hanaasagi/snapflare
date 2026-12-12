import CoreGraphics
import Testing

@testable import SnapFlare

/// What the decoration keeps so that drawing it again costs nothing (F-005, M10.3): the shadow
/// and the blurred wallpaper, each as long as what it is made from stays the same.
@Suite("DecorationCache")
struct DecorationCacheTests {
    private let window = CGRect(x: 0, y: 0, width: 100, height: 60)

    private func screenshot() -> CGImage {
        TestImages.flat(width: 100, height: 60, red: 1, green: 0, blue: 0)
    }

    private func layout(
        margin: Int = 20, cornerRadius: Int = 0, shadow: Int = 50, scale: CGFloat = 1
    ) -> DecorationLayout {
        DecorationLayout(
            style: DecorationStyle(margin: margin, cornerRadius: cornerRadius, shadow: shadow),
            pictureWidth: 100, pictureHeight: 60, scale: scale)
    }

    // MARK: The shadow

    @Test("the shadow of the same part with the same layout is made once")
    func shadowIsKept() throws {
        let cache = DecorationCache()
        let image = screenshot()
        let first = try #require(cache.shadow(of: image, window: window, layout: layout()))
        let second = try #require(cache.shadow(of: image, window: window, layout: layout()))
        #expect(first.image === second.image)
    }

    @Test("a shadow of 0 is no shadow")
    func noShadow() {
        #expect(
            DecorationCache().shadow(of: screenshot(), window: window, layout: layout(shadow: 0))
                == nil)
    }

    @Test(
        "what the shadow is made from changes it: the margin, the corners, the strength, the scale"
    )
    func shadowChanges() throws {
        let cache = DecorationCache()
        let image = screenshot()
        let base = try #require(cache.shadow(of: image, window: window, layout: layout())).image
        for changed in [
            layout(margin: 30), layout(cornerRadius: 10), layout(shadow: 80), layout(scale: 2),
        ] {
            let other = try #require(cache.shadow(of: image, window: window, layout: changed)).image
            #expect(other !== base)
            // And back again: made again, as the cache keeps the last.
            let again = try #require(cache.shadow(of: image, window: window, layout: layout()))
                .image
            #expect(again !== other)
        }
    }

    @Test("another part of the screenshot, or another screenshot, is another shadow")
    func shadowFollowsThePicture() throws {
        let cache = DecorationCache()
        let image = screenshot()
        let base = try #require(cache.shadow(of: image, window: window, layout: layout())).image
        let part = try #require(
            cache.shadow(
                of: image, window: CGRect(x: 0, y: 0, width: 50, height: 60),
                layout: layout())
        ).image
        #expect(part !== base)
        let again = try #require(cache.shadow(of: image, window: window, layout: layout())).image
        let other = try #require(cache.shadow(of: screenshot(), window: window, layout: layout()))
            .image
        #expect(other !== again)
    }

    // MARK: The wallpaper

    private func wallpaper() -> CGImage {
        TestImages.drawn(width: 100, height: 100) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 50, y: 0, width: 50, height: 100))
        }
    }

    @Test("a wallpaper that is made no more than twice as large is drawn as it is")
    func wallpaperAsItIs() {
        let cache = DecorationCache()
        let image = wallpaper()
        #expect(cache.wallpaper(image, covering: CGSize(width: 150, height: 150)) === image)
        #expect(cache.wallpaper(image, covering: CGSize(width: 200, height: 100)) === image)
        #expect(cache.wallpaper(image, covering: CGSize(width: 40, height: 40)) === image)
    }

    @Test("a wallpaper that is made more than twice as large is blurred, and the blur is kept")
    func wallpaperBlurred() {
        let cache = DecorationCache()
        let image = wallpaper()
        let blurred = cache.wallpaper(image, covering: CGSize(width: 400, height: 400))
        #expect(blurred !== image)
        // It is made from the wallpaper shrunk, which is what makes a large blur cheap.
        #expect(blurred.width <= image.width && blurred.height <= image.height)
        #expect(cache.wallpaper(image, covering: CGSize(width: 400, height: 400)) === blurred)
        // The same radius is the same blur, whatever the frame is: 4 times, 400 by 300.
        #expect(cache.wallpaper(image, covering: CGSize(width: 400, height: 300)) === blurred)
    }

    @Test("another enlargement, or another wallpaper, is blurred again")
    func wallpaperBlurredAgain() {
        let cache = DecorationCache()
        let image = wallpaper()
        let four = cache.wallpaper(image, covering: CGSize(width: 400, height: 400))
        let eight = cache.wallpaper(image, covering: CGSize(width: 800, height: 800))
        #expect(eight !== four)
        let other = wallpaper()
        #expect(cache.wallpaper(other, covering: CGSize(width: 800, height: 800)) !== eight)
    }

    // MARK: The outline

    @Test("the outline is the picture with the corners of the layout, in points")
    func outline() {
        let picture = CGRect(x: 10, y: 10, width: 100, height: 60)
        let rounded = DecorationRenderer.outline(of: picture, layout: layout(cornerRadius: 12))
        #expect(rounded.boundingBox == picture)
        #expect(!rounded.contains(CGPoint(x: 10.5, y: 10.5)))
        #expect(rounded.contains(CGPoint(x: 60, y: 40)))
        #expect(rounded.contains(CGPoint(x: 22, y: 22)))
        let square = DecorationRenderer.outline(of: picture, layout: layout(cornerRadius: 0))
        #expect(square.contains(CGPoint(x: 10.5, y: 10.5)))
    }

    @Test("on a Retina screenshot the corners are as round in points as the style says")
    func outlineOnRetina() {
        let picture = CGRect(x: 0, y: 0, width: 100, height: 60)
        let retina = DecorationLayout(
            style: DecorationStyle(cornerRadius: 12), pictureWidth: 200, pictureHeight: 120,
            scale: 2)
        let outline = DecorationRenderer.outline(of: picture, layout: retina)
        #expect(!outline.contains(CGPoint(x: 1, y: 1)))
        #expect(outline.contains(CGPoint(x: 12, y: 12)))
        // 12 points, not 24: this point is inside a corner of radius 12, and outside one of 24.
        #expect(outline.contains(CGPoint(x: 4, y: 4)))
    }
}
