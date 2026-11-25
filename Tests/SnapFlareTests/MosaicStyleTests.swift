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

    @Test("there are three strengths, from weak to strong")
    func strengths() {
        #expect(MosaicStrength.allCases == [.weak, .medium, .strong])
    }

    @Test("a block is 8, 12 or 20 image points on a side")
    func blockSides() {
        #expect(MosaicStrength.allCases.map(\.blockSide) == [8, 12, 20])
    }

    @Test("the blur reaches 10, 16 or 28 image points")
    func blurRadii() {
        #expect(MosaicStrength.allCases.map(\.blurRadius) == [10, 16, 28])
    }

    @Test("every effect and strength, and the labels of the attribute bar, are in the catalog")
    func namesAreInTheCatalog() throws {
        for language in ["en", "zh-Hans"] {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            var keys = MosaicEffect.allCases.map { "editor.effect.\($0.rawValue)" }
            keys += MosaicStrength.allCases.map { "editor.strength.\($0.rawValue)" }
            keys += ["editor.attr.effect", "editor.attr.strength", "editor.attr.brush"]
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
            }
        }
    }
}
