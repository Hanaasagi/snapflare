import Foundation

/// The one global text watermark of a picture (M11.9, F-023). It is not an annotation: it has no
/// box of its own, is not hit, moved or resized, and is drawn over the annotations and the image
/// processing. What is on the picture is decided by the text alone: a text that is empty after
/// stripping is no watermark, whatever the color and the opacity are.
/// How tightly the watermark is tiled (M11.9, added at acceptance): two stops, as the smart
/// mosaic's lever has stops. Sparse is the roomy default; dense pulls the lattice in to about
/// half the room of sparse, for people who want the reference product's tighter texture.
enum WatermarkDensity: String, Sendable, CaseIterable {
    case sparse
    case dense

    /// The room around the tilted words, in multiples of the font size: the same in both
    /// directions so the texture is even. Dense is what the first sparse was; sparse is twice
    /// as roomy again (M11.9 acceptance: the first sparse became the dense stop).
    var gapScale: CGFloat { self == .sparse ? 10 : 5 }
}

struct WatermarkSettings: Equatable, Sendable {
    /// What the user typed, as they typed it. The field shows it as it is; the picture renders
    /// `renderedText`.
    var text: String
    /// One of the palette the editor already has. There is no custom color (M11.9).
    var color: AnnotationColor
    /// How opaque the words are, in percent. Each tool has its own range; the watermark's is
    /// 0 to 100. At 0 the words are kept but not seen.
    var opacity: Int
    /// How tightly the words are tiled. It is remembered with the rest, and is a step of the
    /// history when it changes.
    var density: WatermarkDensity

    static let opacityRange = 0...100
    /// The field takes at most this many characters (M11.9 acceptance: the reference product's
    /// 16-character cap, which the first draft had left out).
    static let textLimit = 16
    /// What a picture starts with: no text, the color the text tool starts with, and 20%.
    static let standard = WatermarkSettings(
        text: "", color: AnnotationStyle().color, opacity: 20, density: .sparse)

    init(
        text: String, color: AnnotationColor, opacity: Int, density: WatermarkDensity = .sparse
    ) {
        self.text = String(text.prefix(Self.textLimit))
        self.color = color
        self.opacity = min(max(opacity, Self.opacityRange.lowerBound), Self.opacityRange.upperBound)
        self.density = density
    }

    /// The text as the picture renders it: the words without the spaces and line breaks at their
    /// ends. Nothing else is changed: what is between the words is the user's.
    var renderedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether there is a watermark to draw. Only the text decides it.
    var isPresent: Bool { !renderedText.isEmpty }
}
