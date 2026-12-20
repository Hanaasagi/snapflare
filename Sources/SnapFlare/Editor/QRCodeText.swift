import Foundation

/// The words of the QR code tool (F-019, M11.3): what the button is called in each of its states,
/// what the badge on a code says to VoiceOver, and what the card says and its buttons are called.
/// The views and the tests ask here, so that the words for a state are decided in one place.
///
/// Every function takes the locale to speak in, and the bundle of the language when a test wants
/// one: how the numbers are written, which plural rules apply and, when no bundle is given, which
/// language it is. A view passes the locale of its environment, so that a preview in Chinese says
/// its words in Chinese.
enum QRCodeText {
    // MARK: The button

    /// The name of the button, which is its tooltip and what VoiceOver says: the button is a
    /// picture and has no room for words. In the states where it is dimmed the name says why.
    static func buttonTitle(
        for state: QRCodeScan.ButtonState, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch state {
        case .scanning:
            String(
                localized: "editor.qr.scanning", defaultValue: "Looking for QR codes…",
                bundle: bundle, locale: locale)
        case .empty:
            String(
                localized: "editor.qr.empty", defaultValue: "No QR code found", bundle: bundle,
                locale: locale)
        case .available:
            String(
                localized: "editor.qr.show", defaultValue: "Show QR codes", bundle: bundle,
                locale: locale)
        case .showing:
            String(
                localized: "editor.qr.hide", defaultValue: "Hide QR codes", bundle: bundle,
                locale: locale)
        }
    }

    /// What VoiceOver says after the name: what a tap does, or why there is nothing to tap.
    static func buttonHelp(
        for state: QRCodeScan.ButtonState, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch state {
        case .scanning:
            String(
                localized: "editor.qr.scanning.help",
                defaultValue: "Searching the picture. The button is ready when it is done.",
                bundle: bundle, locale: locale)
        case .empty:
            String(
                localized: "editor.qr.empty.help",
                defaultValue: "There is no QR code in the part of the picture that is kept.",
                bundle: bundle, locale: locale)
        case .available:
            String(
                localized: "editor.qr.show.help",
                defaultValue: "Puts a badge on each QR code. Point at one to read what it says.",
                bundle: bundle, locale: locale)
        case .showing:
            String(
                localized: "editor.qr.hide.help",
                defaultValue: "Takes the badges off the picture.", bundle: bundle, locale: locale)
        }
    }

    /// How many codes there are, for VoiceOver to say as the value of the button; nil when the
    /// button is dimmed.
    static func buttonValue(
        for state: QRCodeScan.ButtonState, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String? {
        guard state.isEnabled else { return nil }
        let bundle = bundle ?? .snapflare(matching: locale)
        return String(
            localized: "editor.qr.count", defaultValue: "\(state.count) QR codes", bundle: bundle,
            locale: locale)
    }

    // MARK: The badge

    /// What VoiceOver says of the badge at `index` (from 1) of `count`.
    static func badgeLabel(
        index: Int, of count: Int, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        if count <= 1 {
            return String(
                localized: "qr.badge.single", defaultValue: "QR code", bundle: bundle,
                locale: locale)
        }
        return String(
            localized: "qr.badge.numbered", defaultValue: "QR code \(index) of \(count)",
            bundle: bundle, locale: locale)
    }

    static func badgeHint(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.badge.hint", defaultValue: "Shows what the code says.",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    // MARK: The card

    /// The small caption over the words of the card, and what VoiceOver says before them: what
    /// kind of thing the code holds. Nil for a code that holds nothing that can be read.
    static func kind(
        of payload: QRPayload, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String? {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch payload {
        case .link:
            String(
                localized: "qr.card.link", defaultValue: "Link", bundle: bundle, locale: locale)
        case .text:
            String(
                localized: "qr.card.text", defaultValue: "Text", bundle: bundle, locale: locale)
        case .unreadable:
            nil
        }
    }

    /// What the card of a code that could not be read says.
    static func unreadable(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.unreadable",
            defaultValue: "This QR code does not hold text that can be read.",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    static func copy(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.copy", defaultValue: "Copy",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    static func copied(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.copied", defaultValue: "Copied",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    static func open(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.open", defaultValue: "Open in Browser",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    static func expand(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.expand", defaultValue: "Show All",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }

    static func collapse(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        String(
            localized: "qr.card.collapse", defaultValue: "Show Less",
            bundle: bundle ?? .snapflare(matching: locale), locale: locale)
    }
}
