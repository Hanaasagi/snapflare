import Foundation

/// The texts of the automatic mosaic that depend on a state (F-103, M6.2): what the button is
/// called in each of its states, what the capsule on the veil says, and what the note at the
/// bottom says.
/// The views and the tests ask here, so that what is shown for a state is decided in one place.
/// The words that depend on no state, such as "Stop", are here too, so that every word of the
/// feature has one home.
///
/// Every function takes the locale to speak in: how the numbers are written, which plural rules
/// apply and, when no bundle is given, which language it is. A view passes the locale of its
/// environment, so that a preview in Chinese says its words in Chinese; a test can pass the
/// bundle of one language instead.
enum AutoMosaicText {
    /// The name of the button, which is its tooltip and what VoiceOver says. The button is a
    /// picture and has no room for words, so the name is all the words it has: "Smart Mosaic";
    /// with regions on, what a tap does and to how many places; while it detects, that it does.
    static func buttonTitle(
        for state: AutoMosaic.ButtonState, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch state {
        case .idle:
            String(
                localized: "editor.autoMosaic.idle", defaultValue: "Smart Mosaic", bundle: bundle,
                locale: locale)
        case .detecting:
            String(
                localized: "editor.autoMosaic.detecting", defaultValue: "Smart Mosaic (detecting…)",
                bundle: bundle, locale: locale)
        case .hasRegions(let count):
            String(
                localized: "editor.autoMosaic.clear",
                defaultValue: "Clear Smart Mosaic (\(count) places)", bundle: bundle,
                locale: locale)
        }
    }

    /// What VoiceOver says after the name: what a tap does, and while it detects, how to stop.
    static func buttonHelp(
        for state: AutoMosaic.ButtonState, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch state {
        case .idle:
            String(
                localized: "editor.autoMosaic.idle.help",
                defaultValue: "Finds sensitive info in the picture and covers it with mosaic.",
                bundle: bundle, locale: locale)
        case .detecting:
            String(
                localized: "editor.autoMosaic.detecting.help",
                defaultValue: "Detecting. To cancel, use Stop on the picture.", bundle: bundle,
                locale: locale)
        case .hasRegions:
            String(
                localized: "editor.autoMosaic.clear.help",
                defaultValue:
                    "Removes the mosaic that was added automatically. Regions you changed stay.",
                bundle: bundle, locale: locale)
        }
    }

    /// What the capsule on the veil says: that it looks.
    static func capsule(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return String(
            localized: "editor.autoMosaic.capsule", defaultValue: "Looking for sensitive info…",
            bundle: bundle, locale: locale)
    }

    /// The words on the button of the capsule.
    static func stop(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return String(
            localized: "editor.autoMosaic.stop", defaultValue: "Stop", bundle: bundle,
            locale: locale)
    }

    /// The note at the bottom. It says what happened in the words of the user (sensitive info,
    /// covered), and at most one thing to do: look for what was missed. It does not speak of the
    /// detection or of its faults. How many were covered is in the text, and English tells one
    /// item from several: the key has a plural for it.
    static func toast(
        _ toast: AutoMosaic.Toast, bundle: Bundle? = nil, locale: Locale = .current
    ) -> String {
        let bundle = bundle ?? .snapflare(matching: locale)
        return switch toast {
        case .applied(let count):
            String(
                localized: "editor.autoMosaic.toast.applied",
                defaultValue: "Covered \(count) sensitive items. Please check for anything missed.",
                bundle: bundle, locale: locale)
        case .nothingFound:
            String(
                localized: "editor.autoMosaic.toast.none",
                defaultValue: "No sensitive info found. Take a quick look yourself to be sure.",
                bundle: bundle, locale: locale)
        case .alreadyCovered:
            String(
                localized: "editor.autoMosaic.toast.covered",
                defaultValue: "The sensitive info found is already covered.", bundle: bundle,
                locale: locale)
        case .failed:
            String(
                localized: "editor.autoMosaic.toast.failed",
                defaultValue:
                    "Smart Mosaic couldn’t finish, so the picture is unchanged. Try again, or use the Mosaic tool.",
                bundle: bundle, locale: locale)
        }
    }
}
