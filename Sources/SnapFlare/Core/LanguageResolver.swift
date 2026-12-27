import Foundation

/// Works out which language the interface speaks from the user's choice and what the app ships
/// (F-009, ADR-057).
///
/// A pure function: the shipped languages and the system's choice are passed in, so a test asks
/// about any of them without a bundle or a running app. Matching is left to Foundation, which knows
/// that `zh-Hans-CN` is `zh-Hans` and that `zh-Hant`, having no translation, falls back to English —
/// not a truncation to the first two letters.
enum LanguageResolver {
    /// The development language and the last resort: English is always complete (ADR-006).
    static let fallback = "en"

    /// The language to speak for `preference`: the system's choice when following the system, the
    /// chosen one otherwise, matched against the shipped languages and falling back to English.
    static func effectiveLanguage(
        for preference: LanguagePreference,
        systemLanguage: String,
        available: [String]
    ) -> String {
        let wanted = preference == .system ? systemLanguage : preference.rawValue
        return Bundle.preferredLocalizations(
            from: available, forPreferences: [wanted, fallback]
        ).first ?? fallback
    }
}
