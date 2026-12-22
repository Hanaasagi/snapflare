import Foundation
import Testing

@testable import SnapFlare

private let requiredLanguages = ["en", "zh-Hans"]

/// Minimal model of the `.xcstrings` JSON format. String units are supported, and so are
/// substitutions that vary by plural (`%#@name@` in the value, one variant per plural category);
/// a key that varies by device fails the completeness test until this model grows.
private struct StringCatalog: Decodable {
    struct Entry: Decodable {
        struct Localization: Decodable {
            struct StringUnit: Decodable {
                let state: String
                let value: String
            }

            /// One argument of the value that is written once for each plural category.
            struct Substitution: Decodable {
                struct Variants: Decodable {
                    let plural: [String: Variant]
                }

                struct Variant: Decodable {
                    let stringUnit: StringUnit
                }

                let argNum: Int
                let formatSpecifier: String
                let variations: Variants
            }

            let stringUnit: StringUnit?
            let substitutions: [String: Substitution]?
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
///
/// A substitution (`%3$#@name@`, or `%#@name@`) stands for the argument it varies, so it counts as
/// the placeholder that argument would be written as: `%3$lld`.
private func placeholders(
    in text: String,
    substitutions: [String: StringCatalog.Entry.Localization.Substitution] = [:]
) throws -> [String] {
    var text = text
    for (name, substitution) in substitutions {
        for marker in ["%\(substitution.argNum)$#@\(name)@", "%#@\(name)@"] {
            text = text.replacingOccurrences(
                of: marker, with: "%\(substitution.argNum)$\(substitution.formatSpecifier)")
        }
    }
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
                let localization = entry.localizations?[language]
                let unit = localization?.stringUnit
                #expect(unit?.state == "translated", "\(key) is not translated for \(language)")
                #expect(unit?.value.isEmpty == false, "\(key) is empty for \(language)")

                // Every plural category that is written must be complete, and "other" must be
                // there: it is the one a language falls back to.
                for (name, substitution) in localization?.substitutions ?? [:] {
                    let variants = substitution.variations.plural
                    #expect(
                        variants["other"] != nil, "\(key).\(name) has no \"other\" for \(language)")
                    for (category, variant) in variants {
                        let location = "\(key).\(name).\(category) for \(language)"
                        #expect(
                            variant.stringUnit.state == "translated",
                            "\(location) is not translated")
                        #expect(
                            variant.stringUnit.value.contains("%arg"), "\(location) has no %arg")
                    }
                }
            }
        }
    }

    @Test("format placeholders match across languages")
    func placeholdersMatch() throws {
        let catalog = try loadCatalog()

        for (key, entry) in catalog.strings {
            let english = try placeholders(
                in: entry.localizations?["en"]?.stringUnit?.value ?? "",
                substitutions: entry.localizations?["en"]?.substitutions ?? [:])
            for language in requiredLanguages where language != "en" {
                let localization = entry.localizations?[language]
                let value = localization?.stringUnit?.value ?? ""
                #expect(
                    try placeholders(in: value, substitutions: localization?.substitutions ?? [:])
                        == english,
                    "\(key) has different placeholders in \(language)")
            }
        }
    }

    @Test("a substitution that varies by plural counts as the argument it varies")
    func substitutionsCountAsTheirArgument() throws {
        let substitution = StringCatalog.Entry.Localization.Substitution(
            argNum: 3, formatSpecifier: "lld",
            variations: .init(plural: [:]))
        let value = "Size %1$lld × %2$lld, %3$#@annotations@"

        #expect(
            try placeholders(in: value, substitutions: ["annotations": substitution])
                == ["%1$lld", "%2$lld", "%3$lld"])
        // Without the substitution, the marker is only a marker, and does not match.
        #expect(try placeholders(in: value) != ["%1$lld", "%2$lld", "%3$lld"])
    }

    @Test("in Chinese pinning is called 固定到屏幕 in every place that pins, and nothing says 钉")
    func pinningHasOneNameInChinese() throws {
        let catalog = try loadCatalog()

        for (key, entry) in catalog.strings {
            let value = entry.localizations?["zh-Hans"]?.stringUnit?.value ?? ""
            #expect(!value.contains("钉"), "\(key) still says 钉: \(value)")
        }
        func value(_ key: String, _ language: String) -> String? {
            catalog.strings[key]?.localizations?[language]?.stringUnit?.value
        }
        // The thumbnail, the quick edit bar and the drawer name the same thing the same way.
        #expect(value("thumbnail.pin", "zh-Hans") == "固定到屏幕")
        #expect(value("quickEdit.pin", "zh-Hans") == "固定到屏幕")
        #expect(value("drawer.action.pin.help", "zh-Hans") == "固定到屏幕（P）")
        #expect(value("thumbnail.pin", "en") == "Pin to Screen")
        #expect(value("quickEdit.pin", "en") == "Pin to Screen")
        // The menu of a pin, the tip of its handle and the alert, which F-020 has by name.
        #expect(value("pin.unpin", "zh-Hans") == "取消固定")
        #expect(value("pin.menu.unpin", "zh-Hans") == "取消固定")
        #expect(value("pin.menu.unpinAll", "zh-Hans") == "取消全部固定（%d）")
        #expect(value("pin.dragOut.help", "zh-Hans") == "拖进别的应用，固定的图留在这里")
        #expect(value("alert.recentPinFailed.title", "zh-Hans") == "无法将截图固定到屏幕")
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
