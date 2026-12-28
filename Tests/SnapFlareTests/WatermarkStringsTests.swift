import Foundation
import Testing

@testable import SnapFlare

@Suite("Watermark strings")
struct WatermarkStringsTests {
    @Test("the card's words are in the catalog in both languages, not raw keys")
    func cardWords() throws {
        let keys = [
            "editor.watermark.placeholder", "editor.attr.opacity", "editor.attr.density",
            "editor.watermark.density.sparse", "editor.watermark.density.dense",
        ]
        for language in ["en", "zh-Hans"] {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
                #expect(!text.hasPrefix("editor."), "\(key) resolved to a raw key")
            }
        }
    }
}
