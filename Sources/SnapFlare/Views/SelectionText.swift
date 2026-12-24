import CoreGraphics
import Foundation

/// The texts on the selection overlay (F-001, F-002): the size of the selection and the label of
/// a window.
///
/// Like `RecentsText`, each text takes the locale to speak in: the app passes the user's, previews
/// and tests ask for either language.
enum SelectionText {
    /// The most characters an app name takes in a window label; a longer name is cut in the
    /// middle so that the label never grows wider than a small window.
    private static let appNameLimit = 24

    /// "640 × 480", from a width and a height that are already whole numbers.
    static func sizeLabel(width: Int, height: Int, locale: Locale) -> String {
        String(format: RecentsText.string("selection.size", locale: locale), width, height)
    }

    /// "640 × 480", from a size in points: each side is rounded to the nearest whole number, and
    /// a half goes up.
    static func sizeLabel(for size: CGSize, locale: Locale) -> String {
        sizeLabel(
            width: Int(size.width.rounded()), height: Int(size.height.rounded()), locale: locale)
    }

    /// "Finder · 1186 × 527": the label in the middle of a highlighted window.
    static func windowLabel(app: String, size: CGSize, locale: Locale) -> String {
        String(
            format: RecentsText.string("selection.windowLabel", locale: locale), shortened(app),
            Int(size.width.rounded()), Int(size.height.rounded()))
    }

    /// The value column of the magnifier's R row: "Free" in the user's language, the numeric
    /// ratios as they are everywhere. The ratio itself is a Core value; its UI text lives here.
    static func ratioLabel(_ ratio: SelectionRatio, locale: Locale) -> String {
        switch ratio {
        case .free: RecentsText.string("magnifier.ratio.free", locale: locale)
        case .square: "1:1"
        case .r4x3: "4:3"
        case .r16x9: "16:9"
        case .r9x16: "9:16"
        }
    }

    /// What the overlay says over the picture before the user has begun to choose: the name of
    /// the capture, and what to do.
    struct Hint: Equatable {
        let title: String
        let detail: String
    }

    /// The hint of the overlay that chooses the area of a scrolling capture (F-101).
    static func scrollHint(locale: Locale) -> Hint {
        Hint(
            title: RecentsText.string("selection.scrollHint.title", locale: locale),
            detail: RecentsText.string("selection.scrollHint.detail", locale: locale))
    }

    /// `name`, or its first twelve and last eleven characters around an ellipsis when it is
    /// longer than `appNameLimit`.
    static func shortened(_ name: String) -> String {
        guard name.count > appNameLimit else { return name }
        let head = appNameLimit / 2
        let tail = appNameLimit - 1 - head
        return String(name.prefix(head)) + "…" + String(name.suffix(tail))
    }
}
