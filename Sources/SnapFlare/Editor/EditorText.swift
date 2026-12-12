import Foundation

/// The texts of the editor that code puts together (F-005). The others are keys that the views
/// look up themselves.
enum EditorText {
    /// What VoiceOver says for the canvas: its size in pixels, and how many annotations are on it
    /// ("Screenshot, 3,024 × 1,964 pixels, 2 annotations"). English tells one annotation from
    /// several; the key has a plural for it.
    ///
    /// - Parameters:
    ///   - bundle: Where the text comes from. The app's own bundle chooses the language; a test
    ///     passes the bundle of one language.
    ///   - locale: How the numbers are written and which plural rules apply.
    static func canvasAccessibilityLabel(
        pixelWidth: Int, pixelHeight: Int, annotationCount: Int, bundle: Bundle = .snapflare,
        locale: Locale = .current
    ) -> String {
        String(
            localized: "editor.canvas.a11y",
            defaultValue:
                "Screenshot, \(pixelWidth) × \(pixelHeight) pixels, \(annotationCount) annotations",
            bundle: bundle, locale: locale)
    }

    /// The zoom as a whole percent: "70%".
    static func zoomPercent(for scale: CGFloat, locale: Locale) -> String {
        String(
            format: RecentsText.string("editor.zoom.percent", locale: locale),
            Int((scale * 100).rounded()))
    }

    /// What the panel of the decoration says when the margin is smaller than the user asked for,
    /// because the image would have too many pixels: the margin that is drawn, in points.
    static func reducedMarginNote(_ margin: Int, locale: Locale) -> String {
        String(format: RecentsText.string("editor.decorate.note.reduced", locale: locale), margin)
    }

    /// What the swatch of the picture of the user's own is called, for the tooltip and for
    /// VoiceOver: "Choose an image…" while there is none, which says that it asks for one, and
    /// "Custom image" once there is one, which a press brings back.
    static func customImageName(hasImage: Bool, locale: Locale) -> String {
        RecentsText.string(
            hasImage ? "editor.decorate.customImage" : "editor.decorate.customImage.choose",
            locale: locale)
    }

    /// What the swatch of the custom color is called, for the tooltip and for VoiceOver: "Custom
    /// color…" while there is none, which says that it asks for one, and "Custom color #14B8A6"
    /// with the color the user chose.
    static func customColorName(_ color: DecorationColor?, locale: Locale) -> String {
        guard let color else { return RecentsText.string("editor.decorate.custom", locale: locale) }
        return String(
            format: RecentsText.string("editor.decorate.custom.color", locale: locale),
            "#" + color.hex.uppercased())
    }
}
