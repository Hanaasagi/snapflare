import Foundation

/// The text of the notice that says SnapFlare is running. See F-015.
///
/// Like `RecentsText`, it takes the locale to speak in: the app passes the user's, previews and
/// tests ask for either language.
enum LaunchNoticeText {
    /// "SnapFlare is running": the one line of the notice.
    static func running(locale: Locale) -> String {
        RecentsText.string("launch.notice.running", locale: locale)
    }
}
