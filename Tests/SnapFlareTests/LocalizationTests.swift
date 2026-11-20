import Foundation
import Testing

@testable import SnapFlare

private let requiredLanguages = ["en", "zh-Hans"]

/// Minimal model of the `.xcstrings` JSON format. Only plain string units are supported; a key
/// that uses plural or device variations fails the completeness test until this model grows.
private struct StringCatalog: Decodable {
    struct Entry: Decodable {
        struct Localization: Decodable {
            struct StringUnit: Decodable {
                let state: String
                let value: String
            }

            let stringUnit: StringUnit?
        }

        let localizations: [String: Localization]?
    }

    let sourceLanguage: String
    let strings: [String: Entry]
}

private func loadCatalog(file: StaticString = #filePath) throws -> StringCatalog {
    let packageRoot = URL(fileURLWithPath: "\(file)")
        .deletingLastPathComponent()  // SnapFlareTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // package root
    let url = packageRoot.appendingPathComponent(
        "Sources/SnapFlare/Resources/Localizable.xcstrings")
    return try JSONDecoder().decode(StringCatalog.self, from: Data(contentsOf: url))
}

/// Printf-style placeholders such as `%@`, `%d`, `%1$@` or `%.2f`; the literal `%%` is ignored.
private func placeholders(in text: String) throws -> [String] {
    let pattern = #"%(?!%)(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?(?:hh|h|ll|l)?[@dDiuUxXoOfeEgGcCsSp]"#
    let regex = try NSRegularExpression(pattern: pattern)
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }.sorted()
}

@Suite("Localization")
struct LocalizationTests {

    @Test("every catalog entry has a translated, non-empty value for each required language")
    func catalogIsComplete() throws {
        let catalog = try loadCatalog()
        #expect(catalog.sourceLanguage == "en")
        #expect(!catalog.strings.isEmpty)

        for (key, entry) in catalog.strings {
            for language in requiredLanguages {
                let unit = entry.localizations?[language]?.stringUnit
                #expect(unit?.state == "translated", "\(key) is not translated for \(language)")
                #expect(unit?.value.isEmpty == false, "\(key) is empty for \(language)")
            }
        }
    }

    @Test("format placeholders match across languages")
    func placeholdersMatch() throws {
        let catalog = try loadCatalog()

        for (key, entry) in catalog.strings {
            let english = try placeholders(in: entry.localizations?["en"]?.stringUnit?.value ?? "")
            for language in requiredLanguages where language != "en" {
                let value = entry.localizations?[language]?.stringUnit?.value ?? ""
                #expect(
                    try placeholders(in: value) == english,
                    "\(key) has different placeholders in \(language)")
            }
        }
    }

    @Test(
        "compiled resource bundle resolves every key in each required language",
        arguments: requiredLanguages)
    func compiledBundleResolvesKeys(language: String) throws {
        let catalog = try loadCatalog()
        let lprojPath = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: lprojPath))

        for (key, entry) in catalog.strings {
            let expected = try #require(entry.localizations?[language]?.stringUnit?.value)
            let actual = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
            #expect(actual == expected, "\(key) did not resolve for \(language)")
        }
    }
}
