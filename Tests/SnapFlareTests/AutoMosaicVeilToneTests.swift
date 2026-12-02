import CoreGraphics
import Testing

@testable import SnapFlare

/// The tone of the veil of the automatic mosaic follows the picture (F-103): white over a dark
/// one and black over a light one, because a veil is not seen over a picture of its own color.
/// What the two veils look like is for the tests of the veil and for its Previews; what is tested
/// here is how light a picture is and which tone it gets. The pictures are synthetic.
@Suite("AutoMosaicVeilTone")
struct AutoMosaicVeilToneTests {
    private func gray(_ level: Double) -> CGImage {
        TestImages.flat(
            width: 64, height: 48, red: CGFloat(level), green: CGFloat(level),
            blue: CGFloat(level))
    }

    private func lightness(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGFloat {
        AutoMosaicVeilTone.lightness(
            of: TestImages.flat(width: 64, height: 48, red: red, green: green, blue: blue))
    }

    // MARK: How light a picture is

    @Test(
        "a picture of one gray is as light as that gray",
        arguments: [0.0, 0.25, 0.5, 0.75, 1.0])
    func flatGray(level: Double) {
        #expect(abs(AutoMosaicVeilTone.lightness(of: gray(level)) - CGFloat(level)) < 0.02)
    }

    @Test("the eye sees green as lighter than red, and red as lighter than blue, in these measures")
    func weights() {
        #expect(abs(lightness(red: 1, green: 0, blue: 0) - 0.2126) < 0.02)
        #expect(abs(lightness(red: 0, green: 1, blue: 0) - 0.7152) < 0.02)
        #expect(abs(lightness(red: 0, green: 0, blue: 1) - 0.0722) < 0.02)
    }

    @Test(
        "it is the mean of the whole picture: a quarter of it white and the rest black is a quarter"
    )
    func mean() {
        // The white is the upper left corner, which no one row, column or pixel stands for.
        let picture = TestImages.drawn(width: 64, height: 48) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        }

        #expect(abs(AutoMosaicVeilTone.lightness(of: picture) - 0.25) < 0.03)
    }

    @Test("where a picture has nothing the page shows, which is white")
    func nothing() {
        let empty = TestImages.drawn(width: 64, height: 48) { _ in }

        #expect(AutoMosaicVeilTone.lightness(of: empty) > 0.98)
    }

    // MARK: Which tone

    @Test(
        "a dark picture gets the white veil and a light one the black, the change being a little over a half",
        arguments: [
            (0.0, AutoMosaicVeilTone.white), (0.2, .white), (0.5, .white),
            (0.6, .black), (0.8, .black), (1.0, .black),
        ])
    func tone(level: Double, expected: AutoMosaicVeilTone) {
        #expect(AutoMosaicVeilTone(picture: gray(level)) == expected)
    }

    @Test("a page of text on white, which is what most screenshots are, gets the black veil")
    func textOnWhite() {
        let page = TestImages.drawn(width: 640, height: 480) { context in
            context.setFillColor(gray: 0.97, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(gray: 0.15, alpha: 1)
            for line in 0..<30 {
                context.fill(CGRect(x: 40, y: 20 + line * 15, width: 360, height: 5))
            }
        }

        #expect(AutoMosaicVeilTone(picture: page) == .black)
    }

    @Test("the same page, dark, gets the white veil")
    func lightOnDark() {
        let page = TestImages.drawn(width: 640, height: 480) { context in
            context.setFillColor(gray: 0.12, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(gray: 0.85, alpha: 1)
            for line in 0..<30 {
                context.fill(CGRect(x: 40, y: 20 + line * 15, width: 360, height: 5))
            }
        }

        #expect(AutoMosaicVeilTone(picture: page) == .white)
    }

    // MARK: The strengths

    @Test("the strengths of the two veils")
    func strengths() {
        #expect(AutoMosaicVeilTone.white.gray == 1)
        #expect(AutoMosaicVeilTone.white.washAlpha == 0.10)
        #expect(AutoMosaicVeilTone.white.bandAlpha == 0.30)
        #expect(AutoMosaicVeilTone.black.gray == 0)
        #expect(AutoMosaicVeilTone.black.washAlpha == 0.08)
        #expect(AutoMosaicVeilTone.black.bandAlpha == 0.20)
    }

    @Test("at the lightness where the tone changes, the two washes change the picture as much")
    func crossover() {
        let threshold = AutoMosaicVeilTone.lightnessThreshold
        // A wash of strength `a` moves a gray `g` by `a × (1 − g)` towards white, or by `a × g`
        // towards black.
        let towardsWhite = AutoMosaicVeilTone.white.washAlpha * (1 - threshold)
        let towardsBlack = AutoMosaicVeilTone.black.washAlpha * threshold

        #expect(abs(towardsWhite - towardsBlack) < 0.005)
    }
}
