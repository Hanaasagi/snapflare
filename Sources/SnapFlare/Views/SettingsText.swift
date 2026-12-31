import Foundation

/// The texts of the Settings window that are put together from parts. See F-009.
///
/// Like `RecentsText`, each takes the locale to speak in: the app passes the user's, previews and
/// tests ask for either language.
enum SettingsText {
    /// "Version 0.1.0 (7)", or "Version unknown" when the bundle does not say.
    static func version(_ info: AboutInfo, locale: Locale) -> String {
        guard let numbers = info.numbers else {
            return RecentsText.string("settings.about.version.unknown", locale: locale)
        }
        return String(
            format: RecentsText.string("settings.about.version", locale: locale),
            numbers.version, numbers.build)
    }

    /// The source commit, shown small under the version: "· 8e56dd5".
    static func commit(_ sha: String, locale: Locale) -> String {
        String(format: RecentsText.string("settings.about.commit", locale: locale), sha)
    }

    /// "The chosen folder doesn’t exist, so screenshots are saved to ~/Desktop for now."
    static func locationMissing(using folder: String, locale: Locale) -> String {
        String(
            format: RecentsText.string("settings.general.location.missing", locale: locale), folder)
    }

    /// What to say under the recorder about `notice`. `shortcut` writes a combination the way the
    /// keyboard layout names its keys.
    ///
    /// Not called `notice`: the check of ADR-011 reads `.notice(` as a log call.
    static func message(
        for notice: ShortcutSettings.Notice, shortcut: (HotKeyBinding) -> String, locale: Locale
    ) -> String {
        switch notice {
        case .notAShortcut:
            return RecentsText.string("settings.shortcuts.error.notAShortcut", locale: locale)
        case .system(let binding):
            return String(
                format: RecentsText.string("settings.shortcuts.error.system", locale: locale),
                shortcut(binding))
        case .refused(let binding):
            return String(
                format: RecentsText.string("settings.shortcuts.error.refused", locale: locale),
                shortcut(binding))
        case .taken(let binding, let kind):
            return String(
                format: RecentsText.string("settings.shortcuts.notice.taken", locale: locale),
                shortcut(binding), actionName(for: kind, locale: locale))
        }
    }

    /// The inline guide on the Permission page when access is missing: open System Settings to the
    /// named pane and allow SnapFlare. `pane` is the name of the pane on this macOS.
    static func permissionGuide(pane: String, locale: Locale) -> String {
        String(
            format: RecentsText.string("settings.permission.guide", locale: locale), pane)
    }

    /// What VoiceOver calls the Restore Default icon of an action: "Reset Capture to its default
    /// shortcut".
    static func resetA11y(for kind: HotKeyAction, locale: Locale) -> String {
        String(
            format: RecentsText.string("settings.shortcuts.reset.a11y", locale: locale),
            actionName(for: kind, locale: locale))
    }

    /// What an action is called next to its shortcut: "Capture", "Window capture", "Recent
    /// screenshots".
    static func actionName(for kind: HotKeyAction, locale: Locale) -> String {
        RecentsText.string("settings.shortcuts.\(kind.rawValue).label", locale: locale)
    }

    /// What there is to say under the row of an action about what it can do: that Space switches
    /// the region capture to a scrolling one (F-012). Nil for the rows that have nothing to add.
    static func detail(for kind: HotKeyAction, locale: Locale) -> String? {
        guard kind == .region else { return nil }
        return RecentsText.string("settings.shortcuts.region.detail", locale: locale)
    }

    /// What VoiceOver calls the recorder of an action: "Capture shortcut".
    static func recorderLabel(for kind: HotKeyAction, locale: Locale) -> String {
        switch kind {
        case .region:
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.region", locale: locale)
        case .window:
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.window", locale: locale)
        case .fullScreen:
            RecentsText.string("settings.shortcuts.recorder.accessibilityLabel", locale: locale)
        case .scroll:
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.scroll", locale: locale)
        case .recents:
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.recents", locale: locale)
        }
    }

    /// "⌃⌥D isn’t working right now: macOS refused to register it."
    static func notInEffect(shortcut: String, locale: Locale) -> String {
        String(
            format: RecentsText.string("settings.shortcuts.notInEffect", locale: locale), shortcut)
    }

    // MARK: - How long the recent screenshots are kept

    /// What follows a number of days: "day" for one, "days" for any other number. The app speaks
    /// English and Chinese, and Chinese has one form.
    static func retentionUnit(days: Int, locale: Locale) -> String {
        RecentsText.string(
            days == 1 ? "settings.general.recents.unit.one" : "settings.general.recents.unit.other",
            locale: locale)
    }

    /// An item of the pop-up of days: "1 day", "7 days", "30 天".
    static func retentionChoice(days: Int, locale: Locale) -> String {
        "\(days) \(retentionUnit(days: days, locale: locale))"
    }

    /// The question asked before the days are made fewer: "Keep recent screenshots for 3 days?"
    /// English tells one day from several; the key has a plural for it.
    ///
    /// - Parameters:
    ///   - bundle: Where the text comes from. Nil looks up in the language of `locale`; a test
    ///     passes the bundle of one language.
    ///   - locale: How the number is written and which plural rules apply.
    static func shortenTitle(
        days: Int, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        String(
            localized: "alert.shortenRetention.title",
            defaultValue: "Keep recent screenshots for \(days) days?",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    /// What the question says about the screenshots that go now: how many, that this cannot be
    /// undone, and that the files the user saved stay. `bundle` and `locale` are as above.
    static func shortenMessage(
        count: Int, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        String(
            localized: "alert.shortenRetention.message",
            defaultValue:
                "\(count) recent screenshots are older than that and will be deleted now. This can’t be undone. Screenshots you saved to a folder are not affected.",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    // MARK: - Clearing the recent screenshots

    /// What the question before all of them are deleted says: how many go, that the files saved
    /// for them are moved to the Trash (which is what deleting one from the drawer does as well),
    /// and that the copies SnapFlare keeps cannot be had back. `bundle` and `locale` are as above.
    static func clearMessage(
        count: Int, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        String(
            localized: "alert.clearRecents.message",
            defaultValue:
                "\(count) recent screenshots will be deleted. The screenshot files saved for them are moved to the Trash, so you can put them back. SnapFlare’s own copies can’t be recovered.",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }
}
