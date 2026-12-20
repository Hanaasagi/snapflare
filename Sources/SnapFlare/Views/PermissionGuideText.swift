import Foundation

/// The words on the card of the permission guide (F-017), for a state of the card, a version of
/// macOS and a language. Like `RecentsText` it takes the locale to speak in: the app passes the
/// user's, previews and tests ask for either language.
enum PermissionGuideText {
    /// Everything the card says in one state. A field the state does not have is nil.
    struct Card: Equatable {
        let title: String
        /// The sentence under the title: what to do, and where.
        let body: String
        /// A line for macOS 27.3 and later, in A: where to look when the list is not there.
        let fallback: String?
        /// The link that says SnapFlare is not in the list (A only).
        let notListedLink: String?
        /// What VoiceOver says of the icon that is dragged (B only).
        let dragLabel: String?
        /// What VoiceOver says of the button that closes the card.
        let closeLabel: String
    }

    /// The name of the permission in System Settings, in the words of the system that is asked
    /// about: "Screen & System Audio Recording" from macOS 15, "Screen Recording" before.
    static func paneName(version: PermissionGuideVersion, locale: Locale) -> String {
        RecentsText.string(
            version.hasAudioOnlyList
                ? "permission.pane.screen.modern" : "permission.pane.screen.legacy",
            locale: locale)
    }

    static func card(
        for step: PermissionGuideModel.Step, version: PermissionGuideVersion, locale: Locale
    ) -> Card {
        func text(_ key: String) -> String { RecentsText.string(key, locale: locale) }
        func text(_ key: String, _ argument: String) -> String {
            String(format: RecentsText.string(key, locale: locale), argument)
        }
        let close = text("permission.guide.close")
        switch step {
        case .turnOn:
            // From macOS 15 the pane has two lists, and the card says which one by where it is;
            // before, it has the one, and the card says by its name.
            let body =
                version.hasAudioOnlyList
                ? text("permission.guide.a.body.modern")
                : text("permission.guide.a.body.legacy", text("permission.pane.screen.legacy"))
            return Card(
                title: text("permission.guide.a.title"), body: body,
                fallback: version.addsFallbackNote
                    ? text(
                        "permission.guide.a.fallback", paneName(version: version, locale: locale))
                    : nil,
                notListedLink: text("permission.guide.link.notListed"), dragLabel: nil,
                closeLabel: close)
        case .drag:
            return Card(
                title: text("permission.guide.b.title"), body: text("permission.guide.b.body"),
                fallback: nil, notListedLink: nil,
                dragLabel: text("permission.guide.b.drag.label"), closeLabel: close)
        case .clickPlus:
            return Card(
                title: text("permission.guide.c.title"), body: text("permission.guide.c.body"),
                fallback: nil, notListedLink: nil, dragLabel: nil, closeLabel: close)
        }
    }
}
