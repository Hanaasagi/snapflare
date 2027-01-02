import CoreGraphics

/// What an annotation is.
enum AnnotationKind: String, Sendable, CaseIterable {
    case arrow
    /// A straight line between two points: an arrow without its head (M10.1). It is made, hit,
    /// moved and resized as an arrow is.
    case line
    case rectangle
    case ellipse
    case pen
    /// A band of translucent ink dragged along a line of writing (M12.7, F-005): a stroke like
    /// the pen's, but its width is a size of its own (`HighlightWidth`), its ends are flat, and
    /// it colors what is under it instead of covering it. It is made, moved and copied as a
    /// stroke is, and has no handles.
    case highlight
    case text
    /// A numbered step marker (M12.3, F-005): a filled circle with a digit in it, and an optional
    /// arrow pointing away from it. `start` is the centre of the circle, `end` the tip of the
    /// arrow (the same point as `start` when there is no arrow), `number` the digit. It is made
    /// by a press, moved and copied as a shape is, and sized by the three widths.
    case step
    case mosaic
    /// A box the automatic mosaic covers (F-103): the picture under it is turned into pixels or
    /// blurred, the way a mosaic does it, but the shape is two corners and not a path. No tool
    /// makes it, detection does; after that it is moved, resized, changed and deleted like a
    /// rectangle.
    case region
    /// A box that is left as it is while the rest of the picture is darkened (M10.1). The dim is
    /// one layer for all the spotlights there are, with a hole for each; what the annotation
    /// itself has is the box, which is made, moved and resized as a rectangle is. There is no
    /// line round it.
    case spotlight

    /// Made by the path the mouse went along, not by two corners: it has no handles to take hold
    /// of, and it is moved as a whole.
    var isStroke: Bool { self == .pen || self == .highlight || self == .mosaic }

    /// Whether the color of the style is used. A mosaic has none: it is the picture under it, and
    /// so has a region. The dark of a spotlight is black, whatever the color is.
    var usesColor: Bool { self != .mosaic && self != .region && self != .spotlight }

    /// Whether the fill of the style is used: only a rectangle and an ellipse can be filled.
    var canFill: Bool { self == .rectangle || self == .ellipse }

    /// Only text offers the three background choices.
    var hasBackground: Bool { self == .text }

    /// Whether the effect and the strength of the style are used: a mosaic and a region have them.
    var usesEffect: Bool { self == .mosaic || self == .region }

    /// Whether the width of the style is used: the width of a line, or the brush of a mosaic. A
    /// text has none; it has a size. A region has none either: it is a box, and so is a
    /// spotlight, which has no line. A step marker has none: its size is `stepSize`, and a
    /// highlighter's is `highlightWidth` (M12.7).
    var usesWidth: Bool {
        self != .text && self != .region && self != .spotlight && self != .step
            && self != .highlight
    }

    /// Whether the band width of the style is used: how wide a highlighter's band is (M12.7),
    /// dragged as a block slider that counts in points. Only a highlighter has one.
    var usesHighlightWidth: Bool { self == .highlight }

    /// Whether the size of the style is used: the size of the words. Only a text has one.
    var usesTextSize: Bool { self == .text }

    /// Whether the diameter of the style is used: how large a step marker is (M12.3), dragged as
    /// a block slider that counts in points. Only a step marker has one.
    var usesStepSize: Bool { self == .step }

    /// Whether the dim of the style is used: how dark the picture is outside the box. Only a
    /// spotlight has one.
    var usesDim: Bool { self == .spotlight }

    /// Whether the arrow style of the style is used: which shaft and head it is drawn with
    /// (M11.12). Only an arrow has one.
    var usesArrowStyle: Bool { self == .arrow }

    /// The colors the card offers for this kind. All eight for everything but the highlighter,
    /// whose ink is multiplied into the picture: white would paint nothing and black would
    /// black it out, which is a mosaic and not a marker (M12.7).
    var palette: [AnnotationColor] {
        self == .highlight
            ? [.red, .orange, .yellow, .green, .blue, .purple] : AnnotationColor.allCases
    }

    /// The style a tool of this kind starts with, before anything is remembered. Only the
    /// highlighter differs from the common one: a marker is yellow to begin with.
    var standardStyle: AnnotationStyle {
        var style = AnnotationStyle()
        if self == .highlight { style.color = .yellow }
        return style
    }
}

/// A color of the palette, as sRGB with each component from 0 to 1.
struct AnnotationRGB: Sendable, Equatable {
    let red: Double
    let green: Double
    let blue: Double

    /// From the usual 0 to 255 per component.
    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = Double(red) / 255
        self.green = Double(green) / 255
        self.blue = Double(blue) / 255
    }
}

/// The eight colors an annotation can have, in the order the attribute bar shows them. The raw
/// value is the name the catalog uses: `editor.color.<raw value>`.
enum AnnotationColor: String, Sendable, CaseIterable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case black
    case white

    var rgb: AnnotationRGB {
        switch self {
        case .red: AnnotationRGB(255, 59, 48)
        case .orange: AnnotationRGB(255, 149, 0)
        case .yellow: AnnotationRGB(255, 204, 0)
        case .green: AnnotationRGB(52, 199, 89)
        case .blue: AnnotationRGB(0, 122, 255)
        case .purple: AnnotationRGB(175, 82, 222)
        case .black: AnnotationRGB(0, 0, 0)
        case .white: AnnotationRGB(255, 255, 255)
        }
    }

    /// The color of the text on a background of this color: white on the dark ones, black on the
    /// light ones. A fixed table and not a calculation at run time; the tests hold it to a rule,
    /// the brightness 0.299 R + 0.587 G + 0.114 B of the color, with black text from 0.5 up.
    var textColorOnBackground: AnnotationColor {
        switch self {
        case .red, .blue, .purple, .black: .white
        case .orange, .yellow, .green, .white: .black
        }
    }
}

/// The three widths of a line, and of the brush of a mosaic. The raw value is the name the catalog
/// uses: `editor.width.<raw value>`. A text has no width: its size is a `TextSize`.
enum AnnotationWidth: String, Sendable, CaseIterable {
    case thin
    case medium
    case thick

    /// The width of the line of an annotation of `kind` in image points, where one image point is
    /// one point of the screen at 100%. The export multiplies it by the scale of the screenshot,
    /// so on a Retina display the medium line is 8 pixels wide. The brush of a mosaic is wider
    /// than any line, because it covers what it hides.
    func points(for kind: AnnotationKind) -> CGFloat {
        switch (kind, self) {
        case (.mosaic, .thin): 16
        case (.mosaic, .medium): 28
        case (.mosaic, .thick): 48
        case (_, .thin): 2
        case (_, .medium): 4
        case (_, .thick): 8
        }
    }
}

enum TextBackground: String, CaseIterable, Sendable {
    case none, solid, callout
}

/// A target in image coordinates. The last attachment prevents flickering near a corner.
struct CalloutTarget: Equatable, Sendable {
    enum Side: CaseIterable, Sendable {
        case top, right, bottom, left
    }
    var point: CGPoint
    var side: Side?
}

/// How an annotation looks.
struct AnnotationStyle: Sendable, Equatable {
    var color: AnnotationColor = .red
    /// The width of a line, or the brush of a mosaic. A text has none: see `textSize`.
    var width: AnnotationWidth = .medium
    /// How large the words are. Only a text has one.
    var textSize: TextSize = .standard
    /// Only rectangles and ellipses fill.
    var isFilled = false
    var textBackground: TextBackground = .none
    /// What a mosaic does to the picture under it. Only a mosaic and a region have one.
    var effect: MosaicEffect = .pixelate
    /// How strong a mosaic is. Only a mosaic and a region have one.
    var strength: MosaicStrength = .medium
    /// How dark the picture is outside a spotlight. Only a spotlight has one.
    var dim: SpotlightDim = .medium
    /// Which shaft and head an arrow is drawn with (M11.12). Only an arrow has one.
    var arrowStyle: ArrowStyle = .stroked
    /// How large a step marker is (M12.3): the diameter of its circle. Only a step marker has one.
    var stepSize: StepSize = .medium
    /// How wide a highlighter's band is (M12.7). Only a highlighter has one.
    var highlightWidth: HighlightWidth = .medium
}

/// One thing drawn on a screenshot (F-005). Its coordinates are image points: the origin is the
/// top left corner of the image, y grows downward, and one point is 1/scale of a pixel of the
/// screenshot, so the annotation keeps its place whatever the zoom is.
struct Annotation: Sendable, Equatable, Identifiable {
    typealias ID = Int

    let id: ID
    let kind: AnnotationKind
    /// Where an arrow starts, or one corner of a rectangle or an ellipse, or the first point of a
    /// stroke, or the top left corner of a text.
    var start: CGPoint
    /// Where an arrow ends (the tip), or the opposite corner of a rectangle or an ellipse, or the
    /// last point of a stroke, or the bottom right corner of a text. The box of a text is as large
    /// as its words are, and is measured when they change, so the geometry here needs no fonts.
    var end: CGPoint
    /// The points the mouse went through to draw a pen or a mosaic, in order; empty for the other
    /// kinds.
    var points: [CGPoint] = []
    /// What a text says; empty for the other kinds.
    var text = ""
    var style: AnnotationStyle
    /// A region the automatic mosaic put in, which the user has not touched since: moved, resized
    /// or given another effect. Clearing the automatic mosaic takes these away and leaves the
    /// rest, and closing the window does not ask about them. Always false for the other kinds.
    var isAuto = false
    /// The smart mosaic target this region came from, if any. It survives a user edit so that a
    /// deletion can still keep that target excluded for this picture. Nil for user-made kinds.
    var autoTargetID: Int?
    /// Where an arrow bends towards (M11.11): the control point of its curve, nil for a straight
    /// one. The curve does not go through it — its middle is halfway between the middle of the
    /// line and this point — and the handle the mouse takes is drawn on it. **An arrow and a step
    /// marker use it**; everything reads it through `Annotation.curve`, nil for the other kinds.
    var bend: CGPoint?
    /// The digit of a step marker (M12.3), from 1 up; nil for the other kinds. The next one is
    /// worked out from the markers already on the picture, not stored, so undo, delete, paste and
    /// renumbering all keep it consistent without a counter of its own.
    var number: Int?
    /// Retained while another text background hides the tail. Never a tool default.
    var callout: CalloutTarget?

    /// The same annotation under another identity: what a paste makes. A copy is the user's: they
    /// made it.
    func with(id: ID) -> Annotation {
        Annotation(
            id: id, kind: kind, start: start, end: end, points: points, text: text, style: style,
            bend: bend, number: number, callout: callout)
    }
}
