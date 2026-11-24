import Foundation

/// The texts of the list of recent screenshots. See F-010.
///
/// Each text takes the locale to speak in. The app passes the user's, previews and tests ask for
/// either language, and a language the app has no translation for gets English.
enum RecentsText {
    /// "Drag to another app · Click to edit · Keeps the last 5"
    static func hint(limit: Int, locale: Locale) -> String {
        String(format: string("recents.hint", locale: locale), limit)
    }

    /// "Press ⌃⌥D to capture the whole screen. Finished screenshots stay here." With no shortcut
    /// set, it sends the user to Settings to set one.
    static func emptyMessage(shortcut: String?, locale: Locale) -> String {
        guard let shortcut else { return string("recents.empty.messageUnset", locale: locale) }
        return String(format: string("recents.empty.message", locale: locale), shortcut)
    }

    /// "3024 × 1964": the size of the original in pixels.
    static func size(width: Int, height: Int, locale: Locale) -> String {
        String(format: string("recents.size", locale: locale), width, height)
    }

    /// What VoiceOver says for one screenshot: its time and its size.
    static func accessibilityLabel(
        time: String, width: Int, height: Int, locale: Locale
    ) -> String {
        String(format: string("recents.a11y.item", locale: locale), time, width, height)
    }

    /// The size of the original of `item`, or nil for a damaged record, which does not know it.
    static func size(of item: RecentItem, locale: Locale) -> String? {
        item.details.map { size(width: $0.pixelWidth, height: $0.pixelHeight, locale: locale) }
    }

    /// What VoiceOver says for `item`: its time and size, or that it cannot be read.
    static func accessibilityLabel(of item: RecentItem, now: Date, locale: Locale) -> String {
        guard let details = item.details else {
            return string("recents.damaged.title", locale: locale)
        }
        return accessibilityLabel(
            time: RecentTimeText.text(for: item.capturedAt, now: now, locale: locale),
            width: details.pixelWidth, height: details.pixelHeight, locale: locale)
    }

    /// The whole text of a tile, which does not always fit in it: "5 minutes ago · 3024 × 1964".
    /// A damaged record says that it is.
    static func tooltip(of item: RecentItem, now: Date, locale: Locale) -> String {
        guard let size = size(of: item, locale: locale) else {
            return string("recents.damaged.message", locale: locale)
        }
        return RecentTimeText.text(for: item.capturedAt, now: now, locale: locale) + " · " + size
    }

    static func justNow(locale: Locale) -> String {
        string("recents.time.justNow", locale: locale)
    }

    /// The text of `key` in the language of the app that fits `locale` best, English when none
    /// does.
    static func string(_ key: String, locale: Locale) -> String {
        let bundle = Bundle.snapflare
        let language = Bundle.preferredLocalizations(
            from: bundle.localizations, forPreferences: [locale.identifier(.bcp47), "en"]
        ).first
        let localized =
            language
            .flatMap { bundle.path(forResource: $0, ofType: "lproj") }
            .flatMap { Bundle(path: $0) }
        return (localized ?? bundle).localizedString(forKey: key, value: nil, table: nil)
    }
}
