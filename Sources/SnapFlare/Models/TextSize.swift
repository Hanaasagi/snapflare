import CoreGraphics

/// How large the words of a text are (F-005, M3.2b): one of eight sizes, from 12 to 96 points, the
/// way a font size menu offers them. The raw value is the size in points.
///
/// A text has a size of its own and no width: the three widths of `AnnotationWidth` are for
/// lines and for the brush of a mosaic.
enum TextSize: Int, Sendable, CaseIterable {
    case pt12 = 12
    case pt16 = 16
    case pt24 = 24
    case pt36 = 36
    case pt48 = 48
    case pt60 = 60
    case pt72 = 72
    case pt96 = 96

    /// What a new text is set in, and what a style that nothing has changed has.
    static let standard = TextSize.pt24

    /// The size of the font in image points, where one image point is one point of the screen at
    /// 100%. The export multiplies it by the scale of the screenshot, as it does a line.
    var points: CGFloat { CGFloat(rawValue) }

    var backgroundRadius: CGFloat { (points * 0.2).rounded() }

    /// The size nearest to `points`; the smaller of the two when it is as near to both. This is
    /// what the handle of a text does with the size the mouse asks for.
    static func nearest(toPoints points: CGFloat) -> TextSize {
        allCases.min { abs($0.points - points) < abs($1.points - points) } ?? standard
    }
}
