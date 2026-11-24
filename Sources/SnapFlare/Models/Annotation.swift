import CoreGraphics

/// What an annotation is. Pen, text and mosaic are for M3.2.
enum AnnotationKind: String, Sendable, CaseIterable {
    case arrow
    case rectangle
    case ellipse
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
}

/// The three widths of a line. The raw value is the name the catalog uses:
/// `editor.width.<raw value>`.
enum AnnotationWidth: String, Sendable, CaseIterable {
    case thin
    case medium
    case thick

    /// The width of the line in image points, where one image point is one point of the screen at
    /// 100%. The export multiplies it by the scale of the screenshot, so on a Retina display the
    /// medium line is 8 pixels wide.
    var points: CGFloat {
        switch self {
        case .thin: 2
        case .medium: 4
        case .thick: 8
        }
    }
}

/// How an annotation looks.
struct AnnotationStyle: Sendable, Equatable {
    var color: AnnotationColor = .red
    var width: AnnotationWidth = .medium
    /// Filled with the color, without any transparency. Only rectangles and ellipses fill.
    var isFilled = false
}

/// One thing drawn on a screenshot (F-005). Its coordinates are image points: the origin is the
/// top left corner of the image, y grows downward, and one point is 1/scale of a pixel of the
/// screenshot, so the annotation keeps its place whatever the zoom is.
struct Annotation: Sendable, Equatable, Identifiable {
    typealias ID = Int

    let id: ID
    let kind: AnnotationKind
    /// Where an arrow starts, or one corner of a rectangle or an ellipse.
    var start: CGPoint
    /// Where an arrow ends (the tip), or the opposite corner of a rectangle or an ellipse.
    var end: CGPoint
    var style: AnnotationStyle
}
