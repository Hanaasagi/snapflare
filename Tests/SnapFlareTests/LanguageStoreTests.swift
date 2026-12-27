import Foundation
import Testing

@testable import SnapFlare

/// The shared language state: a choice is stored and published as a whole snapshot (F-009,
/// ADR-057).
@MainActor
@Suite("Language store")
struct LanguageStoreTests {
    private func store(
        _ preference: LanguagePreference = .system, systemLanguage: String = "en",
        saved: @escaping (LanguagePreference) -> Void = { _ in }
    ) -> LanguageStore {
        LanguageStore(
            preference: preference, available: ["en", "zh-Hans"],
            systemLanguage: { systemLanguage },
            currentLocale: { Locale(identifier: "en_US") }, save: saved)
    }

    @Test("the snapshot carries the choice, the language and the locale together")
    func snapshot() {
        let subject = store(.simplifiedChinese)
        #expect(subject.snapshot.preference == .simplifiedChinese)
        #expect(subject.snapshot.language == "zh-Hans")
        #expect(subject.snapshot.uiLocale.identifier.contains("zh"))
    }

    @Test("a choice is stored and published at once")
    func select() {
        var stored: [LanguagePreference] = []
        let subject = store(.system, systemLanguage: "en", saved: { stored.append($0) })
        #expect(subject.snapshot.language == "en")
        subject.select(.simplifiedChinese)
        #expect(stored == [.simplifiedChinese])
        #expect(subject.snapshot.language == "zh-Hans")
        #expect(subject.snapshot.preference == .simplifiedChinese)
    }

    @Test("choosing the language the system already has still stores the fixed choice")
    func sameLanguageStillStores() {
        var stored: [LanguagePreference] = []
        let subject = store(.system, systemLanguage: "zh-Hans", saved: { stored.append($0) })
        #expect(subject.snapshot.language == "zh-Hans")
        subject.select(.simplifiedChinese)
        // The language shown does not change, but the choice is kept: next start it is fixed.
        #expect(stored == [.simplifiedChinese])
        #expect(subject.snapshot.preference == .simplifiedChinese)
    }

    @Test("following the system looks again when the system changed")
    func refresh() {
        var system = "en"
        let subject = LanguageStore(
            preference: .system, available: ["en", "zh-Hans"],
            systemLanguage: { system }, currentLocale: { Locale(identifier: "en_US") },
            save: { _ in })
        #expect(subject.snapshot.language == "en")
        system = "zh-Hans"
        subject.refresh()
        #expect(subject.snapshot.language == "zh-Hans")
    }

    @Test("a fixed choice does not follow the system")
    func fixedIgnoresSystem() {
        var system = "en"
        let subject = LanguageStore(
            preference: .english, available: ["en", "zh-Hans"],
            systemLanguage: { system }, currentLocale: { Locale(identifier: "en_US") },
            save: { _ in })
        system = "zh-Hans"
        subject.refresh()
        #expect(subject.snapshot.language == "en")
    }
}
