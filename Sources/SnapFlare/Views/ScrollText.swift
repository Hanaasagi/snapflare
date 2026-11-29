import Foundation

/// The texts of the control bar of a scrolling capture (F-101): what it says in each phase, and
/// what its buttons are called.
///
/// Like `RecentsText`, each text takes the locale to speak in: the app passes the user's, previews
/// and tests ask for either language. What the bar says about the picture in the middle of the
/// capture is the title; what the user can do about it is the detail.
enum ScrollText {
    struct Status: Equatable {
        let title: String
        let detail: String
    }

    /// What the bar says of `display`.
    static func status(for display: ScrollDisplay, locale: Locale) -> Status {
        switch display.phase {
        case .ready:
            return lines("ready", locale: locale)
        case .capturing:
            let height = display.height.formatted(.number.locale(locale))
            return Status(
                title: String(
                    format: RecentsText.string("scroll.bar.capturing.title", locale: locale),
                    height),
                detail: RecentsText.string("scroll.bar.capturing.detail", locale: locale))
        case .lostTrack(.tooFast):
            return lines("tooFast", locale: locale)
        case .lostTrack(.unclear):
            return lines("unclear", locale: locale)
        case .paused:
            return lines("paused", locale: locale)
        case .nearLimit:
            return lines("nearLimit", locale: locale)
        case .atLimit:
            return lines("atLimit", locale: locale)
        case .finishing:
            return lines("finishing", locale: locale)
        }
    }

    /// "Done": the name of a button of the bar.
    static func title(of button: ScrollBarGeometry.Button, locale: Locale) -> String {
        RecentsText.string(key(of: button), locale: locale)
    }

    /// "Finish and save the scrolling screenshot": the tooltip of a button of the bar.
    static func help(for button: ScrollBarGeometry.Button, locale: Locale) -> String {
        RecentsText.string(key(of: button) + ".help", locale: locale)
    }

    /// "Scrolling capture": what VoiceOver calls the bar.
    static func barLabel(locale: Locale) -> String {
        RecentsText.string("scroll.bar.accessibilityLabel", locale: locale)
    }

    private static func lines(_ phase: String, locale: Locale) -> Status {
        Status(
            title: RecentsText.string("scroll.bar.\(phase).title", locale: locale),
            detail: RecentsText.string("scroll.bar.\(phase).detail", locale: locale))
    }

    private static func key(of button: ScrollBarGeometry.Button) -> String {
        switch button {
        case .reselect: "scroll.bar.reselect"
        case .cancel: "scroll.bar.cancel"
        case .done: "scroll.bar.done"
        }
    }
}
