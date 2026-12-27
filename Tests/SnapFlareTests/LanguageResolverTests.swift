import Foundation
import Testing

@testable import SnapFlare

/// The choice of language, resolved against what the app ships (F-009, ADR-057).
@Suite("Language resolver")
struct LanguageResolverTests {
    private let available = ["en", "zh-Hans"]

    @Test("a fixed language is itself when it is shipped")
    func fixedLanguage() {
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .english, systemLanguage: "zh-Hans", available: available) == "en")
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .simplifiedChinese, systemLanguage: "en", available: available) == "zh-Hans")
    }

    @Test("following the system takes the system's language")
    func followSystem() {
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "zh-Hans", available: available) == "zh-Hans")
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "en", available: available) == "en")
    }

    @Test("a region or script variant matches the language it belongs to")
    func variantsMatch() {
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "zh-Hans-CN", available: available) == "zh-Hans")
        // Traditional Chinese has no translation: it falls back to English, not to zh-Hans.
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "zh-Hant", available: available) == "en")
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "fr-FR", available: available) == "en")
    }

    @Test("a language the app does not ship falls back to English")
    func fallback() {
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .simplifiedChinese, systemLanguage: "en", available: ["en"]) == "en")
        #expect(
            LanguageResolver.effectiveLanguage(
                for: .system, systemLanguage: "zh-Hans", available: ["en"]) == "en")
    }
}
