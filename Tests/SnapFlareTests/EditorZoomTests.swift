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
