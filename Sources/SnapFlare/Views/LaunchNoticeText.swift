import Foundation

/// The text of the notice that says SnapFlare is running (F-015), and of the one a second copy
/// of the app shows before it quits (F-018).
///
/// Like `RecentsText`, it takes the locale to speak in: the app passes the user's, previews and
/// tests ask for either language.
enum LaunchNoticeText {
    /// The two lines of the notice of a second copy: what is the matter, and what to do about it.
    struct Lines: Equatable {
        let title: String
        let hint: String
    }

    /// "SnapFlare is running": the one line of the notice.
    static func running(locale: Locale) -> String {
        RecentsText.string("launch.notice.running", locale: locale)
    }

    /// "Another copy of SnapFlare is already running" and "Quit it first, then open SnapFlare
    /// again.": what a second copy says, a line each. The title must not be the line of
    /// `running`, which says the app that was just opened is the one that runs.
    static func alreadyRunning(locale: Locale) -> Lines {
        Lines(
            title: RecentsText.string("instance.notice.title", locale: locale),
            hint: RecentsText.string("instance.notice.hint", locale: locale))
    }

    /// What VoiceOver is told: the line, and the hint after it when there is one.
    static func spoken(_ text: String, hint: String?) -> String {
        guard let hint else { return text }
        return text + ". " + hint
    }
}
