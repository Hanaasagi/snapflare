import Foundation
import Testing

@testable import SnapFlare

/// Reading the language before the settings are ready (F-025): the stored choice is parsed without
/// building the preference cache or the shared store, so the install question and the second copy's
/// notice never initialize the formal cache early.
@MainActor
@Suite("SettingsLanguageReadiness")
struct SettingsLanguageReadinessTests {
    @Test("the read-only locale follows the stored choice in both languages")
    func readOnlyLocale() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("zh-Hans", forKey: AppPreferences.uiLanguageKey)
        #expect(LanguageStore.readOnlyLocale(in: temporary.defaults).identifier.contains("zh"))
        temporary.defaults.set("en", forKey: AppPreferences.uiLanguageKey)
        #expect(LanguageStore.readOnlyLocale(in: temporary.defaults).identifier.contains("en"))
    }

    @Test("an unknown or absent choice follows the system")
    func unknownFollowsSystem() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let absent = LanguageStore.readOnlyLocale(in: temporary.defaults)
        #expect(AppPreferences.storedUILanguage(in: temporary.defaults) == .system)
        temporary.defaults.set("klingon", forKey: AppPreferences.uiLanguageKey)
        #expect(AppPreferences.storedUILanguage(in: temporary.defaults) == .system)
        // An unknown choice resolves like no choice at all: the system's language.
        #expect(LanguageStore.readOnlyLocale(in: temporary.defaults) == absent)
    }

    @Test("the read-only store starts from the stored choice and writes a selection straight back")
    func readOnlyStore() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("zh-Hans", forKey: AppPreferences.uiLanguageKey)
        let store = LanguageStore.readOnly(in: temporary.defaults)
        #expect(store.snapshot.preference == .simplifiedChinese)
        store.select(.english)
        #expect(temporary.defaults.string(forKey: AppPreferences.uiLanguageKey) == "en")
        #expect(store.snapshot.preference == .english)
    }
}
