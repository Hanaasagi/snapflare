import Foundation

/// The texts of the recents drawer. See F-013.
///
/// Like `RecentsText`, each takes the locale to speak in: the app passes the user's, previews and
/// tests ask for either language. What the drawer shares with the popover is read from the same
/// keys.
enum DrawerText {
    /// "Recent Screenshots": what VoiceOver calls the drawer.
    static func accessibilityLabel(locale: Locale) -> String {
        RecentsText.string("drawer.a11y.label", locale: locale)
    }

    /// "Copy (↩)": what the copy button says when the pointer rests on it.
    static func copyHelp(locale: Locale) -> String {
        RecentsText.string("drawer.action.copy.help", locale: locale)
    }

    /// "Pin to Screen (P)".
    static func pinHelp(locale: Locale) -> String {
        RecentsText.string("drawer.action.pin.help", locale: locale)
    }

    /// "Delete (⌫) and move its saved file to the Trash".
    static func deleteHelp(locale: Locale) -> String {
        RecentsText.string("drawer.action.delete.help", locale: locale)
    }

    /// What the empty card says under "No screenshots yet": which key starts a capture. With no
    /// shortcut set, it sends the user to Settings to set one.
    static func emptyMessage(shortcut: String?, locale: Locale) -> String {
        guard let shortcut else {
            return RecentsText.string("drawer.empty.messageUnset", locale: locale)
        }
        return String(format: RecentsText.string("drawer.empty.message", locale: locale), shortcut)
    }

    /// The label under a tile: how long ago the screenshot was taken.
    static func caption(of record: RecentRecord, now: Date, locale: Locale) -> String {
        RecentTimeText.text(for: record.capturedAt, now: now, locale: locale)
    }

    /// What VoiceOver says for a tile: its time and its size, or that it cannot be read. The
    /// drawer does not draw the size, and VoiceOver still tells it.
    static func tileLabel(of record: RecentRecord, now: Date, locale: Locale) -> String {
        guard let details = record.details else {
            return RecentsText.string("recents.damaged.title", locale: locale)
        }
        return RecentsText.accessibilityLabel(
            time: caption(of: record, now: now, locale: locale), width: details.pixelWidth,
            height: details.pixelHeight, locale: locale)
    }

    /// The whole text of a tile, which does not always fit under it: "5 minutes ago · 3024 × 1964".
    /// A record that cannot be read says so.
    static func tooltip(of record: RecentRecord, now: Date, locale: Locale) -> String {
        guard let details = record.details else {
            return RecentsText.string("recents.damaged.message", locale: locale)
        }
        return caption(of: record, now: now, locale: locale) + " · "
            + RecentsText.size(
                width: details.pixelWidth, height: details.pixelHeight, locale: locale)
    }

    /// What VoiceOver calls the buttons of a tile.
    static func actionName(_ target: DrawerGeometry.Target, locale: Locale) -> String {
        switch target {
        case .body: RecentsText.string("recents.action.edit", locale: locale)
        case .copy: RecentsText.string("recents.action.copy", locale: locale)
        case .pin: RecentsText.string("thumbnail.pin", locale: locale)
        case .delete: RecentsText.string("recents.action.delete", locale: locale)
        }
    }
}
