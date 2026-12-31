import Combine
import Foundation
import os

/// The language the whole app speaks, shared by every window (F-009, ADR-057).
///
/// One instance on the main thread is the truth. The windows read its snapshot and never touch the
/// preference themselves; only the store writes it. A choice is stored at once and published as a
/// whole snapshot — the choice, the language it resolves to and the locale together — so a window
/// never sees the preference of one choice and the language of another.
///
/// Changing the language does not restart the app. The SwiftUI roots take the locale from the
/// environment that `LanguageRoot` sets from this snapshot, and the AppKit controls watch the same
/// snapshot to refresh the strings they hold.
@MainActor
final class LanguageStore: ObservableObject {
    /// What the app speaks now.
    struct Snapshot: Equatable, Sendable {
        /// What the user chose.
        let preference: LanguagePreference
        /// The language the choice resolves to, a tag such as `en` or `zh-Hans`.
        let language: String
        /// The locale to look up and format with. Following the system keeps the user's region; a
        /// fixed language is named by itself.
        let uiLocale: Locale
    }

    /// The app-wide instance. Before the settings are ready it is a read-only store that parses the
    /// stored choice without building the preference cache (F-025); at readiness the startup replaces
    /// it with `.live(preferences:)`, bound to the one formal cache, so there is a single writer.
    static var shared = LanguageStore.readOnly()

    /// The locale the app speaks now, readable from any thread — for `LocalizedError` and
    /// other text built outside the main actor. Kept in step with `snapshot`.
    nonisolated static var currentLocale: Locale { localeBox.withLock { $0 } }
    nonisolated private static let localeBox = OSAllocatedUnfairLock(initialState: Locale.current)

    @Published private(set) var snapshot: Snapshot

    private let available: [String]
    private let systemLanguage: () -> String
    private let currentLocale: () -> Locale
    private let save: (LanguagePreference) -> Void

    /// - Parameters:
    ///   - preference: The choice to start from.
    ///   - available: The languages the app ships, as tags.
    ///   - systemLanguage: The language macOS has in effect for the app, asked again on refresh.
    ///   - currentLocale: The user's locale, for "follow the system" to keep their region.
    ///   - save: Stores the choice; it is in effect from then on.
    init(
        preference: LanguagePreference,
        available: [String],
        systemLanguage: @escaping () -> String,
        currentLocale: @escaping () -> Locale,
        save: @escaping (LanguagePreference) -> Void
    ) {
        self.available = available
        self.systemLanguage = systemLanguage
        self.currentLocale = currentLocale
        self.save = save
        snapshot = Self.resolve(
            preference, available: available,
            systemLanguage: systemLanguage(), currentLocale: currentLocale())
        let locale = snapshot.uiLocale
        Self.localeBox.withLock { $0 = locale }
    }

    /// The user chose a language. The choice is stored even when it resolves to the language already
    /// shown: following the system that happens to be Chinese is still a choice to keep following,
    /// and must not become a fixed Chinese next time.
    func select(_ preference: LanguagePreference) {
        save(preference)
        publish(preference)
    }

    /// Looks again at the system's language, for "follow the system" after the system changed.
    /// Nothing is published when the snapshot is the same.
    func refresh() {
        publish(snapshot.preference)
    }

    private func publish(_ preference: LanguagePreference) {
        let next = Self.resolve(
            preference, available: available,
            systemLanguage: systemLanguage(), currentLocale: currentLocale())
        if next != snapshot {
            snapshot = next
            let locale = next.uiLocale
            Self.localeBox.withLock { $0 = locale }
        }
    }

    private static func resolve(
        _ preference: LanguagePreference, available: [String],
        systemLanguage: String, currentLocale: Locale
    ) -> Snapshot {
        let language = LanguageResolver.effectiveLanguage(
            for: preference, systemLanguage: systemLanguage, available: available)
        // The locale speaks the resolved language, so looking up and formatting agree; the
        // user's region is kept for dates and numbers (F-009, ADR-057).
        let identifier: String
        if let region = currentLocale.region?.identifier {
            identifier = "\(language)-\(region)"
        } else {
            identifier = language
        }
        return Snapshot(
            preference: preference, language: language, uiLocale: Locale(identifier: identifier))
    }

    /// A store that reads the stored choice directly, without the preference cache: for the second
    /// copy's notice and anything shown before the settings are ready (F-025). Selecting still stores
    /// the choice, written straight to the defaults.
    static func readOnly(in defaults: UserDefaults = .standard) -> LanguageStore {
        LanguageStore(
            preference: AppPreferences.storedUILanguage(in: defaults),
            available: Bundle.snapflare.localizations.filter { $0 != "Base" },
            systemLanguage: {
                Bundle.snapflare.preferredLocalizations.first ?? LanguageResolver.fallback
            },
            currentLocale: { .current },
            save: { defaults.set($0.rawValue, forKey: AppPreferences.uiLanguageKey) })
    }

    /// The locale for text shown before the settings are ready (the install question): the stored
    /// choice resolved once, without building a store or the preference cache (F-025).
    static func readOnlyLocale(in defaults: UserDefaults = .standard) -> Locale {
        resolve(
            AppPreferences.storedUILanguage(in: defaults),
            available: Bundle.snapflare.localizations.filter { $0 != "Base" },
            systemLanguage: Bundle.snapflare.preferredLocalizations.first
                ?? LanguageResolver.fallback,
            currentLocale: .current
        ).uiLocale
    }

    /// The store as the app has it: the stored choice, the shipped languages, and the system's.
    static func live(preferences: AppPreferences) -> LanguageStore {
        LanguageStore(
            preference: preferences.uiLanguage,
            available: Bundle.snapflare.localizations.filter { $0 != "Base" },
            systemLanguage: {
                Bundle.snapflare.preferredLocalizations.first ?? LanguageResolver.fallback
            },
            currentLocale: { .current },
            save: { preferences.setUiLanguage($0) })
    }
}

extension LanguageStore {
    /// A store for previews: a choice that is kept in memory only. Selecting still changes the
    /// snapshot, so a picker in a preview speaks the language it is given.
    static func preview(
        _ preference: LanguagePreference = .system, systemLanguage: String = "en"
    ) -> LanguageStore {
        LanguageStore(
            preference: preference, available: ["en", "zh-Hans"],
            systemLanguage: { systemLanguage },
            currentLocale: { Locale(identifier: "en_US") },
            save: { _ in })
    }
}
