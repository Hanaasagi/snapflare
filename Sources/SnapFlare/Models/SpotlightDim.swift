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

/// What a spotlight looks like apart from its dim, in image points. The geometry, the renderer and
/// the previews all use these, so they are here and not in any of them.
enum SpotlightLook {
    /// The radius of the corners of the hole.
    static let cornerRadius: CGFloat = 6

    /// The width of the white line round the hole, and how opaque it is. It shows where the dim
    /// begins, and it is what the mouse takes hold of.
    static let borderWidth: CGFloat = 1.5
    static let borderOpacity: CGFloat = 0.9

    /// The radius of the corners of a hole in `box`: `cornerRadius`, or half the short side when
    /// the box is too small for it.
    static func cornerRadius(for box: CGRect) -> CGFloat {
        min(cornerRadius, min(box.width, box.height) / 2)
    }
}
