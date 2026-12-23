import CoreGraphics
import Testing

@testable import SnapFlare

/// Tests for `PixelSampler.sample(at:in:from:scale:)`.
///
/// Coordinate conventions used here:
/// - `display` rect is in AppKit global coordinates (y grows up, origin at display bottom-left).
/// - Cursor is in AppKit global coordinates.
/// - The test image is created with `TestImages.redBlue`: left half red, right half blue.
///   Because the split is purely horizontal, it is unaffected by y-axis conventions.
@Suite("PixelSampler")
struct PixelSamplerTests {
    // 100×100 display, 1 pt = 1 px.
    private let display1x = CGRect(x: 0, y: 0, width: 100, height: 100)
    private let image1x = TestImages.redBlue(width: 100, height: 100)

    // 100 pt × 100 pt display at 2× Retina.
    private let display2x = CGRect(x: 0, y: 0, width: 100, height: 100)
    private let image2x = TestImages.redBlue(width: 200, height: 200)

    // ── cellCount ────────────────────────────────────────────────────────────────

    @Test("cellCount is 27")
    func cellCountIs27() {
        #expect(PixelSampler.cellCount == 27)
    }

    // ── Color sampling ────────────────────────────────────────────────────────────

    @Test("cursor on the red half returns a red center color")
    func redHalfColor() {
        // cursor x=25 → pixel column 25, which is in the red half (< 50).
        let sample = PixelSampler.sample(
            at: CGPoint(x: 25, y: 50), in: display1x, from: image1x, scale: 1)
        let color = MagnifierColor(sample.centerColor)
        #expect(color != nil)
        #expect((color?.r ?? 0) >= 200)  // strongly red
        #expect((color?.g ?? 255) < 20)
        #expect((color?.b ?? 255) < 20)
    }

    @Test("cursor on the blue half returns a blue center color")
    func blueHalfColor() {
        // cursor x=75 → pixel column 75, which is in the blue half (>= 50).
        let sample = PixelSampler.sample(
            at: CGPoint(x: 75, y: 50), in: display1x, from: image1x, scale: 1)
        let color = MagnifierColor(sample.centerColor)
        #expect(color != nil)
        #expect((color?.r ?? 255) < 20)
        #expect((color?.g ?? 255) < 20)
        #expect((color?.b ?? 0) >= 200)  // strongly blue
    }

    // ── 2× Retina scale ──────────────────────────────────────────────────────────

    @Test("at 2× scale, cursor on the red half still returns red")
    func redHalf2x() {
        // cursor x=25 pt → rawCX = 50 px. image width = 200 px, half = 100 px. Column 50 < 100 → red.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 25, y: 50), in: display2x, from: image2x, scale: 2)
        let color = MagnifierColor(sample.centerColor)
        #expect((color?.r ?? 0) >= 200)
        #expect((color?.b ?? 255) < 20)
    }

    @Test("at 2× scale, cursor on the blue half returns blue")
    func blueHalf2x() {
        // cursor x=60 pt → rawCX = 120 px. image width = 200 px, half = 100 px. Column 120 >= 100 → blue.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 60, y: 50), in: display2x, from: image2x, scale: 2)
        let color = MagnifierColor(sample.centerColor)
        #expect((color?.r ?? 255) < 20)
        #expect((color?.b ?? 0) >= 200)
    }

    // ── deviceX / deviceY ─────────────────────────────────────────────────────────

    @Test("deviceX equals raw pixel column for a cursor inside the display")
    func deviceXCenter() {
        // cursor x=40 → rawCX = 40, inside display, not clamped.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 40, y: 50), in: display1x, from: image1x, scale: 1)
        #expect(sample.deviceX == 40)
    }

    @Test("deviceY equals distance from top of display for a cursor inside the display")
    func deviceYCenter() {
        // cursor y=70 (AppKit y-up) → rawCY = display.maxY − 70 = 100 − 70 = 30 from top.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 50, y: 70), in: display1x, from: image1x, scale: 1)
        #expect(sample.deviceY == 30)
    }

    @Test("deviceX is 0 for a cursor at the left edge")
    func deviceXLeft() {
        let sample = PixelSampler.sample(
            at: CGPoint(x: 0, y: 50), in: display1x, from: image1x, scale: 1)
        #expect(sample.deviceX == 0)
    }

    @Test("deviceY is 0 for a cursor at the top edge of the display (AppKit maxY)")
    func deviceYTop() {
        // AppKit y = display.maxY = 100 → rawCY = 100 − 100 = 0 → top pixel row.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 50, y: 100), in: display1x, from: image1x, scale: 1)
        #expect(sample.deviceY == 0)
    }

    // ── Patch dimensions ──────────────────────────────────────────────────────────

    @Test("the patch from a large image is cellCount × cellCount pixels")
    func patchSize() {
        let n = PixelSampler.cellCount
        let sample = PixelSampler.sample(
            at: CGPoint(x: 50, y: 50), in: display1x, from: image1x, scale: 1)
        #expect(sample.patch.width == n)
        #expect(sample.patch.height == n)
    }

    // ── Edge clamping ─────────────────────────────────────────────────────────────

    @Test("cursor at the left edge returns a valid sample without crashing")
    func leftEdge() {
        // rawCX = 0, clamped upward to half = 13. Patch fits.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 0, y: 50), in: display1x, from: image1x, scale: 1)
        #expect(sample.patch.width > 0)
        #expect(sample.patch.height > 0)
    }

    @Test("cursor at the right edge returns a valid sample without crashing")
    func rightEdge() {
        let sample = PixelSampler.sample(
            at: CGPoint(x: 99, y: 50), in: display1x, from: image1x, scale: 1)
        #expect(sample.patch.width > 0)
        #expect(sample.patch.height > 0)
    }

    @Test("cursor at the top edge returns a valid sample without crashing")
    func topEdge() {
        // AppKit y = display.maxY → rawCY = 0, clamped upward to half = 9.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 50, y: 100), in: display1x, from: image1x, scale: 1)
        #expect(sample.patch.width > 0)
        #expect(sample.patch.height > 0)
    }

    @Test("cursor at the bottom edge returns a valid sample without crashing")
    func bottomEdge() {
        // AppKit y = 0 → rawCY = 100, clamped down to maxCY = 90.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 50, y: 0), in: display1x, from: image1x, scale: 1)
        #expect(sample.patch.width > 0)
        #expect(sample.patch.height > 0)
    }

    // ── Small image guard ─────────────────────────────────────────────────────────

    @Test("image smaller than cellCount does not crash and returns a valid patch")
    func tinyImageNoCrash() {
        let tinyImage = TestImages.redBlue(width: 2, height: 2)
        let tinyDisplay = CGRect(x: 0, y: 0, width: 2, height: 2)
        // Must not fatal-error.
        let sample = PixelSampler.sample(
            at: CGPoint(x: 1, y: 1), in: tinyDisplay, from: tinyImage, scale: 1)
        #expect(sample.patch.width > 0)
        #expect(sample.patch.height > 0)
    }

    @Test("image exactly 1×1 pixel does not crash")
    func singlePixelNoCrash() {
        let image = TestImages.solid(width: 1, height: 1, red: 1, green: 0, blue: 0)
        let display = CGRect(x: 0, y: 0, width: 1, height: 1)
        let sample = PixelSampler.sample(
            at: CGPoint(x: 0.5, y: 0.5), in: display, from: image, scale: 1)
        #expect(sample.patch.width > 0)
    }
}
