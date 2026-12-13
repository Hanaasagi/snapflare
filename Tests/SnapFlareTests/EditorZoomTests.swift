import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("EditorZoom")
struct EditorZoomTests {
    private let image = CGSize(width: 1512, height: 982)
    private let viewport = CGSize(width: 1323, height: 722)

    @Test("a zoom that fits shows the whole image, and follows the viewport")
    func fitFollows() {
        let fit = EditorZoom.fit(imageSize: image, viewport: viewport)
        #expect(fit.mode == .fit)
        #expect(fit.scale == 0.7009)

        // A larger window: 1500 × 850 → min(1500 ÷ 1560, 850 ÷ 1030) = 0.8252.
        let larger = fit.viewportChanged(
            imageSize: image, viewport: CGSize(width: 1500, height: 850))
        #expect(larger.mode == .fit)
        #expect(larger.scale == 0.8252)

        // A much smaller one: never below 5%.
        let tiny = fit.viewportChanged(imageSize: image, viewport: CGSize(width: 40, height: 40))
        #expect(tiny.mode == .fit)
        #expect(tiny.scale == 0.05)
    }

    @Test("a scale the user chose does not follow the viewport")
    func fixedStays() {
        let fixed = EditorZoom.fixed(2)
        let after = fixed.viewportChanged(
            imageSize: image, viewport: CGSize(width: 300, height: 200))
        #expect(after == fixed)
        #expect(after.mode == .fixed)
        #expect(after.scale == 2)
    }

    @Test("zooming in or out leaves fit and turns into a fixed scale, 1.25 at a time")
    func steps() {
        let fit = EditorZoom.fit(imageSize: image, viewport: viewport)
        let bigger = fit.zoomedIn()
        #expect(bigger.mode == .fixed)
        #expect(abs(bigger.scale - 0.7009 * 1.25) < 1e-12)

        let smaller = fit.zoomedOut()
        #expect(smaller.mode == .fixed)
        #expect(abs(smaller.scale - 0.7009 / 1.25) < 1e-12)

        // At the end of the range the scale stays, and so does the mode.
        #expect(EditorZoom.fixed(16).zoomedIn() == EditorZoom.fixed(16))
        #expect(EditorZoom.fixed(0.05).zoomedOut() == EditorZoom.fixed(0.05))
    }

    @Test("a chosen scale is kept between 5% and 1600%")
    func fixedIsClamped() {
        #expect(EditorZoom.fixed(100).scale == 16)
        #expect(EditorZoom.fixed(0.001).scale == 0.05)
        #expect(EditorZoom.actualSize.scale == 1)
        #expect(EditorZoom.actualSize.mode == .fixed)
    }

    // MARK: Opening

    /// What the window of a picture 830 points wide, taken from a display of 1470 × 923, gives
    /// the canvas: 878 × 778, the picture and its border wide, and as high as the display allows.
    private let canvas = CGSize(width: 878, height: 778)

    @Test("a picture that is legible whole opens whole, in a fit that follows the window")
    func opensWhole() {
        let zoom = EditorZoom.opening(imageSize: image, viewport: viewport)
        #expect(zoom == .fit(imageSize: image, viewport: viewport))
        #expect(zoom.mode == .fit)
    }

    @Test("a long picture, which would be shown at 31%, opens at the fit of its width: 100%")
    func opensLong() {
        // 1660 × 4926 pixels of a Retina display: 830 × 2463 points.
        let long = CGSize(width: 830, height: 2463)
        let whole = EditorZoom.fit(imageSize: long, viewport: canvas)
        #expect(whole.scale == 0.3098)

        let zoom = EditorZoom.opening(imageSize: long, viewport: canvas)
        #expect(zoom == .fixed(1))
        // The top of the picture is what is in view, and the window can be any size after.
        #expect(
            zoom.viewportChanged(imageSize: long, viewport: CGSize(width: 300, height: 200)) == zoom
        )
    }

    @Test("a long picture that is wider than the window opens at the fit of its width, under 100%")
    func opensLongAndWide() {
        let zoom = EditorZoom.opening(
            imageSize: CGSize(width: 3000, height: 9000), viewport: CGSize(width: 1323, height: 778)
        )
        // 1323 ÷ 3048 = 0.434…, where the whole picture would be 0.0861.
        #expect(zoom == .fixed(0.434))
    }

    @Test("a picture that is held back by its width is as wide as the window lets it be, whole")
    func opensWideWhole() {
        // 6000 × 400: 0.2187 whole, and the width is what holds it back: there is no more to give.
        let wide = CGSize(width: 6000, height: 400)
        let zoom = EditorZoom.opening(imageSize: wide, viewport: CGSize(width: 1323, height: 778))
        #expect(zoom == .fit(imageSize: wide, viewport: CGSize(width: 1323, height: 778)))
    }

    @Test("the limit is half: at 50% the picture opens whole, a hair under it the picture is long")
    func limit() {
        let room = CGSize(width: 1000, height: 600)
        // 600 ÷ (1152 + 48) = 0.5 exactly, and 600 ÷ (1153 + 48) = 0.4995.
        let atTheLimit = CGSize(width: 100, height: 1152)
        let under = CGSize(width: 100, height: 1153)
        #expect(EditorZoom.fit(imageSize: atTheLimit, viewport: room).scale == 0.5)
        #expect(EditorZoom.opening(imageSize: atTheLimit, viewport: room).mode == .fit)
        #expect(EditorZoom.fit(imageSize: under, viewport: room).scale == 0.4995)
        #expect(EditorZoom.opening(imageSize: under, viewport: room) == .fixed(1))
    }

    @Test("a scroller that has a column of its own takes its width out of the fit of the width")
    func opensLongWithAScroller() {
        let long = CGSize(width: 830, height: 2463)
        // (878 − 15) ÷ 878 = 0.9829: a picture of this scale does not need a scroller across.
        let zoom = EditorZoom.opening(imageSize: long, viewport: canvas, scrollerWidth: 15)
        #expect(zoom == .fixed(0.9829))
        #expect(zoom.scale * (long.width + 48) <= canvas.width - 15)
        // A picture that is legible whole needs no scroller: it is not made smaller for one.
        #expect(
            EditorZoom.opening(imageSize: image, viewport: viewport, scrollerWidth: 15)
                == .fit(imageSize: image, viewport: viewport))
    }

    @Test("a click on the percentage goes to the whole of a long picture, and the next one back")
    func longPictureToggles() {
        let long = CGSize(width: 830, height: 2463)
        let opening = EditorZoom.opening(imageSize: long, viewport: canvas)

        let whole = opening.toggled(imageSize: long, viewport: canvas)
        #expect(whole == .fit(imageSize: long, viewport: canvas))
        #expect(whole.toggled(imageSize: long, viewport: canvas) == opening)
    }

    @Test("a click on the percentage goes from fit to 100%, and from anything else back to fit")
    func toggle() {
        let fit = EditorZoom.fit(imageSize: image, viewport: viewport)
        #expect(fit.toggled(imageSize: image, viewport: viewport) == .actualSize)

        let back = EditorZoom.fixed(3).toggled(imageSize: image, viewport: viewport)
        #expect(back == fit)

        // 100% is a fixed scale like any other: the next click is fit again.
        #expect(EditorZoom.actualSize.toggled(imageSize: image, viewport: viewport) == fit)
    }
}
