import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@Suite("MosaicStyle")
struct MosaicStyleTests {
    @Test("there are two effects: the blocks first, then the blur")
    func effects() {
        #expect(MosaicEffect.allCases == [.pixelate, .blur])
    }

    @Test("the strength is a percentage from 25 to 100, and the three words of old are 25, 50, 80")
    func strengths() {
        #expect(MosaicStrength.range == 25...100)
        #expect(MosaicStrength.presets == [.weak, .medium, .strong])
        #expect(MosaicStrength.presets.map(\.percent) == [25, 50, 80])
        #expect(MosaicStrength.medium == MosaicStrength(percent: 50))
    }

    @Test("a strength outside the range is the nearest end of it")
    func clamping() {
        #expect(MosaicStrength(percent: 0).percent == 25)
        #expect(MosaicStrength(percent: -30).percent == 25)
        #expect(MosaicStrength(percent: 24).percent == 25)
        #expect(MosaicStrength(percent: 101).percent == 100)
        #expect(MosaicStrength(percent: 5000).percent == 100)
        #expect(MosaicStrength(percent: 63).percent == 63)
    }

    @Test("a block is 8, 12 or 20 image points on a side at the three presets")
    func blockSides() {
        #expect(MosaicStrength.presets.map(\.blockSide) == [8, 12, 20])
    }

    @Test("the blur reaches 10, 16 or 28 image points at the three presets")
    func blurRadii() {
        #expect(MosaicStrength.presets.map(\.blurRadius) == [10, 16, 28])
    }

    @Test("between the presets the sizes change in a straight line, up to 28 and 40 at 100 percent")
    func sizesBetween() {
        let sides = [
            (25, 8.0), (30, 8.8), (50, 12.0), (65, 16.0), (80, 20.0), (90, 24.0), (100, 28.0),
        ]
        for (percent, side) in sides {
            let strength = MosaicStrength(percent: percent)
            #expect(abs(strength.blockSide - side) < 0.0001, "\(percent): \(strength.blockSide)")
        }
        let radii = [(25, 10.0), (50, 16.0), (65, 22.0), (80, 28.0), (100, 40.0)]
        for (percent, radius) in radii {
            let strength = MosaicStrength(percent: percent)
            let got = strength.blurRadius
            #expect(abs(got - radius) < 0.0001, "\(percent): \(got)")
        }
    }

    @Test("a stronger mosaic is never a smaller one: blocks and blur grow with every percent")
    func growsWithTheStrength() {
        var side: CGFloat = 0
        var radius: CGFloat = 0
        for percent in MosaicStrength.range {
            let strength = MosaicStrength(percent: percent)
            #expect(strength.blockSide >= side, "block at \(percent)")
            #expect(strength.blurRadius >= radius, "blur at \(percent)")
            side = strength.blockSide
            radius = strength.blurRadius
        }
    }

    @Test("strengths a percent apart often come to the same size in pixels, which pictures go by")
    func sizesInPixels() {
        // At 2 pixels to the point a block is 16 pixels at 25 percent, and one percent more is a
        // third of a pixel: the same size, which a cache of pictures goes by. Two percent more
        // is not.
        let scale: CGFloat = 2
        func pixels(_ percent: Int) -> Int {
            MosaicPicture.pixels(
                of: MosaicStrength(percent: percent), effect: .pixelate, scale: scale)
        }
        #expect(pixels(25) == 16)
        #expect(pixels(26) == 16)
        #expect(pixels(27) == 17)
        #expect(pixels(50) == 24)
        #expect(pixels(58) > pixels(50))
        #expect(MosaicPicture.pixels(of: .medium, effect: .blur, scale: scale) == 32)
        #expect(MosaicPicture.blockPixels(of: .strong, scale: scale) == 40)
        #expect(MosaicPicture.radiusPixels(of: .weak, scale: scale) == 20)
    }

    @Test("every effect, and the names of the attribute card's controls, are in the catalog")
    func namesAreInTheCatalog() throws {
        for language in ["en", "zh-Hans"] {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            var keys = MosaicEffect.allCases.map { "editor.effect.\($0.rawValue)" }
            keys += ["editor.attr.effect", "editor.attr.strength", "editor.attr.brush"]
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
            }
        }
    }
}
