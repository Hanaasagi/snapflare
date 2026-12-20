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
    /// again (pid: 4321).": what a second copy says, a line each, where 4321 is the number of the
    /// process of the copy that runs, `holder`, for a user who has to find it. The title must not
    /// be the line of `running`, which says the app that was just opened is the one that runs.
    static func alreadyRunning(locale: Locale, holder: Int32? = nil) -> Lines {
        Lines(
            title: RecentsText.string("instance.notice.title", locale: locale),
            hint: hint(locale: locale, holder: holder))
    }

    /// What to do about the copy that runs: with its process number when it is known, without it
    /// when it is not.
    private static func hint(locale: Locale, holder: Int32?) -> String {
        guard let holder else { return RecentsText.string("instance.notice.hint", locale: locale) }
        let format = RecentsText.string("instance.notice.hint.pid", locale: locale)
        // Without the locale: a process number is not a quantity, and 4321 is not "4,321".
        return String(format: format, Int64(holder))
    }

    /// What VoiceOver is told: the line, and the hint after it when there is one.
    static func spoken(_ text: String, hint: String?) -> String {
        guard let hint else { return text }
        return text + ". " + hint
    }
}
