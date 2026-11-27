import Foundation

/// The texts of the pins that are not drawn by SwiftUI: tooltips and the items of the menu. See
/// F-105. What SwiftUI draws, the words on the handle and on the badge, are looked up by their key
/// where they are drawn.
///
/// Like `RecentsText`, each text takes the locale to speak in: the app passes the user's, tests
/// ask for either language.
enum PinText {
    /// "Pin to Screen": the tooltip of the pin button on the thumbnail.
    static func pinButtonHelp(locale: Locale) -> String {
        RecentsText.string("thumbnail.pin", locale: locale)
    }

    /// "Unpin": the tooltip of the button that unpins a pin.
    static func unpinHelp(locale: Locale) -> String {
        RecentsText.string("pin.unpin", locale: locale)
    }

    /// "Drag into another app. The pin stays here.": the tooltip of the handle.
    static func dragOutHelp(locale: Locale) -> String {
        RecentsText.string("pin.dragOut.help", locale: locale)
    }

    /// "Copy": the item of the menu that puts the picture on the clipboard.
    static func copyTitle(locale: Locale) -> String {
        RecentsText.string("pin.menu.copy", locale: locale)
    }

    /// "Actual Size": the item of the menu that brings the pin back to 100%.
    static func actualSizeTitle(locale: Locale) -> String {
        RecentsText.string("pin.menu.actualSize", locale: locale)
    }

    /// "Unpin": the item of the menu that unpins this pin.
    static func unpinTitle(locale: Locale) -> String {
        RecentsText.string("pin.menu.unpin", locale: locale)
    }

    /// "Unpin All (3)": the item of the menu that unpins every pin, with how many there are.
    static func unpinAllTitle(count: Int, locale: Locale) -> String {
        String(format: RecentsText.string("pin.menu.unpinAll", locale: locale), count)
    }
}
