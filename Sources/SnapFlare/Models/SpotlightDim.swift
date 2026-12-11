import CoreGraphics

/// How strongly a spotlight darkens what is outside it (F-005, M10.1): the opacity of the black
/// layer over the picture. The raw value is the name the catalog uses: `editor.dim.<raw value>`.
enum SpotlightDim: String, Sendable, CaseIterable {
    case weak
    case medium
    case strong

    /// How opaque the black layer is, from 0 to 1.
    var opacity: Double {
        switch self {
        case .weak: 0.35
        case .medium: 0.55
        case .strong: 0.75
        }
    }
}

/// What a spotlight looks like apart from its dim, in image points. The hole has no line round
/// it: the dim ends at the edge of the box, and a line drawn there only made a hard seam between
/// the lit part and the dim part (F-005, M10.1, after the first trial on a real screen).
enum SpotlightLook {
    /// The radius of the corners of the hole.
    static let cornerRadius: CGFloat = 6

    /// The radius of the corners of a hole in `box`: `cornerRadius`, or half the short side when
    /// the box is too small for it.
    static func cornerRadius(for box: CGRect) -> CGFloat {
        min(cornerRadius, min(box.width, box.height) / 2)
    }
}
