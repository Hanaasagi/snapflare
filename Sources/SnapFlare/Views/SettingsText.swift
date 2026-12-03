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
        case .needsModifier:
            return RecentsText.string("settings.shortcuts.error.needsModifier", locale: locale)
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

    /// What a capture is called next to its shortcut: "Capture", "Window capture".
    static func actionName(for kind: ScreenshotCaptureKind, locale: Locale) -> String {
        RecentsText.string("settings.shortcuts.\(kind.rawValue).label", locale: locale)
    }

    /// What there is to say under the row of a capture about what it can do: that Space switches
    /// the region capture to a scrolling one (F-012). Nil for the rows that have nothing to add.
    static func detail(for kind: ScreenshotCaptureKind, locale: Locale) -> String? {
        guard kind == .region else { return nil }
        return RecentsText.string("settings.shortcuts.region.detail", locale: locale)
    }

    /// The title of the part of the page that lists the optional direct shortcuts.
    static func directTitle(locale: Locale) -> String {
        RecentsText.string("settings.shortcuts.direct.title", locale: locale)
    }

    /// What the direct shortcuts spare the user, and that they may be left empty.
    static func directDetail(locale: Locale) -> String {
        RecentsText.string("settings.shortcuts.direct.detail", locale: locale)
    }

    /// What VoiceOver calls the recorder of a capture: "Capture shortcut".
    static func recorderLabel(for kind: ScreenshotCaptureKind, locale: Locale) -> String {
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
        }
    }

    /// "⌃⌥D isn’t working right now: macOS refused to register it."
    static func notInEffect(shortcut: String, locale: Locale) -> String {
        String(
            format: RecentsText.string("settings.shortcuts.notInEffect", locale: locale), shortcut)
    }
}
