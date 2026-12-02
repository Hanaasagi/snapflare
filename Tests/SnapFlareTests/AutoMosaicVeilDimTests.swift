import CoreGraphics
import Testing

@testable import SnapFlare

/// How much the picture is dimmed under the veil of the automatic mosaic (F-103). The veil is
/// white over every picture, and a white veil is not seen over a white page, which is what most
/// screenshots are; so a light picture is dimmed a little while the veil is on, as much as it
/// takes for the band to be seen and no more. What the veil looks like is for the tests of the
/// veil and for its Previews; what is tested here is how light a picture is and how much it is
/// dimmed. The pictures are synthetic.
@Suite("AutoMosaicVeilDim")
struct AutoMosaicVeilDimTests {
    private func gray(_ level: Double) -> CGImage {
        TestImages.flat(
            width: 64, height: 48, red: CGFloat(level), green: CGFloat(level),
            blue: CGFloat(level))
    }

    private func lightness(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGFloat {
        AutoMosaicVeilDim.lightness(
            of: TestImages.flat(width: 64, height: 48, red: red, green: green, blue: blue))
    }

    // MARK: How light a picture is

    @Test(
        "a picture of one gray is as light as that gray",
        arguments: [0.0, 0.25, 0.5, 0.75, 1.0])
    func flatGray(level: Double) {
        #expect(abs(AutoMosaicVeilDim.lightness(of: gray(level)) - CGFloat(level)) < 0.02)
    }

    @Test("the eye sees green as lighter than red, and red as lighter than blue, in these measures")
    func weights() {
        #expect(abs(lightness(red: 1, green: 0, blue: 0) - 0.2126) < 0.02)
        #expect(abs(lightness(red: 0, green: 1, blue: 0) - 0.7152) < 0.02)
        #expect(abs(lightness(red: 0, green: 0, blue: 1) - 0.0722) < 0.02)
    }

    @Test(
        "it is the light end of the picture, not the mean: a quarter of it white and the rest black is white"
    )
    func lightEnd() {
        // The white is the upper left corner, which no one row, column or pixel stands for.
        let picture = TestImages.drawn(width: 64, height: 48) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        }

        #expect(AutoMosaicVeilDim.lightness(of: picture) > 0.95)
    }

    @Test("a speck of white in a dark picture, less than a tenth of it, is not its light end")
    func aSpeck() {
        let picture = TestImages.drawn(width: 64, height: 48) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 14, height: 10))
        }

        #expect(AutoMosaicVeilDim.lightness(of: picture) < 0.2)
    }

    @Test("where a picture has nothing the page shows, which is white")
    func nothing() {
        let empty = TestImages.drawn(width: 64, height: 48) { _ in }

        #expect(AutoMosaicVeilDim.lightness(of: empty) > 0.98)
    }

    // MARK: How much it is dimmed

    @Test("the numbers: the band must stand 6% of the range above the picture, which is 15 of 255")
    func numbers() {
        #expect(AutoMosaicVeilDim.visibleStep == 0.06)
        #expect(abs(AutoMosaicVeilDim.lightestGround - 0.8) < 1e-9)
        #expect(abs(AutoMosaicVeilDim.maximum - 0.2) < 1e-9)
    }

    @Test(
        "how much a picture of this lightness is dimmed",
        arguments: [
            (0.0, 0.0), (0.5, 0.0), (0.77, 0.0), (0.78, 0.0025), (0.9, 0.1209), (0.95, 0.1623),
            (1.0, 0.2),
        ])
    func amounts(lightness: Double, expected: Double) {
        let amount = AutoMosaicVeilDim.amount(forLightness: CGFloat(lightness))

        #expect(abs(amount - CGFloat(expected)) < 0.001)
    }

    @Test("the lighter the picture, the more it is dimmed, and never more than the maximum")
    func neverMoreThanTheMaximum() {
        var before: CGFloat = 0
        for step in 0...100 {
            let amount = AutoMosaicVeilDim.amount(forLightness: CGFloat(step) / 100)

            #expect(amount >= before, "lightness \(step)%")
            #expect(amount <= AutoMosaicVeilDim.maximum + 1e-9, "lightness \(step)%")
            before = amount
        }
    }

    @Test(
        "over any picture the band stands out as far as it must, and a dimmed one is dimmed no more"
    )
    func theBandIsSeen() {
        let wash = AutoMosaicVeilView.washAlpha
        let band = AutoMosaicVeilView.bandAlpha
        for step in 0...100 {
            let lightness = CGFloat(step) / 100
            let amount = AutoMosaicVeilDim.amount(forLightness: lightness)
            // The picture under the band: with the wash on it, and dimmed. The band at its
            // strongest lifts it by its strength of what is left to white.
            let ground = (wash + (1 - wash) * lightness) * (1 - amount)
            let lift = band * (1 - ground)

            #expect(lift >= AutoMosaicVeilDim.visibleStep - 1e-9, "lightness \(step)%")
            if amount > 0 {
                #expect(abs(lift - AutoMosaicVeilDim.visibleStep) < 1e-9, "lightness \(step)%")
            }
        }
    }

    // MARK: Which pictures

    @Test(
        "a dark picture is not dimmed and a light one is",
        arguments: [(0.0, false), (0.4, false), (0.7, false), (0.85, true), (1.0, true)])
    func byPicture(level: Double, isDimmed: Bool) {
        #expect((AutoMosaicVeilDim(picture: gray(level)).amount > 0) == isDimmed)
    }

    @Test("a white picture is dimmed as much as can be")
    func white() {
        #expect(AutoMosaicVeilDim(picture: gray(1)).amount > AutoMosaicVeilDim.maximum - 0.005)
    }

    @Test("a page of text on white, which is what most screenshots are, is dimmed")
    func textOnWhite() {
        let page = TestImages.drawn(width: 640, height: 480) { context in
            context.setFillColor(gray: 0.97, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(gray: 0.15, alpha: 1)
            for line in 0..<30 {
                context.fill(CGRect(x: 40, y: 20 + line * 15, width: 360, height: 5))
            }
        }

        #expect(AutoMosaicVeilDim(picture: page).amount > 0.15)
    }

    @Test("the same page, dark, is not dimmed")
    func lightOnDark() {
        let page = TestImages.drawn(width: 640, height: 480) { context in
            context.setFillColor(gray: 0.12, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(gray: 0.85, alpha: 1)
            for line in 0..<30 {
                context.fill(CGRect(x: 40, y: 20 + line * 15, width: 360, height: 5))
            }
        }

        #expect(AutoMosaicVeilDim(picture: page).amount == 0)
    }

    @Test(
        "a page that is white but for a dark side is dimmed as a white one is: the band has to be seen on the white"
    )
    func whiteWithADarkSide() {
        let page = TestImages.drawn(width: 640, height: 480) { context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(gray: 0.1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 192, height: 480))
        }

        #expect(AutoMosaicVeilDim(picture: page).amount > AutoMosaicVeilDim.maximum - 0.005)
    }

    @Test("a picture that is not dimmed has none, and the amount is what it says")
    func none() {
        #expect(AutoMosaicVeilDim.none.amount == 0)
        #expect(AutoMosaicVeilDim(amount: 0.1).amount == 0.1)
        #expect(AutoMosaicVeilDim(amount: 0.1) == AutoMosaicVeilDim(amount: 0.1))
        #expect(AutoMosaicVeilDim(amount: 0.1) != AutoMosaicVeilDim.none)
    }
}
