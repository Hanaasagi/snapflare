import CoreGraphics

/// What a mosaic does to the picture under it (F-005). The raw value is the name the catalog
/// uses: `editor.effect.<raw value>`.
enum MosaicEffect: String, Sendable, CaseIterable {
    /// Blocks of one color each.
    case pixelate
    /// The picture, smeared.
    case blur
}

/// How strong a mosaic is. The raw value is the name the catalog uses:
/// `editor.strength.<raw value>`.
enum MosaicStrength: String, Sendable, CaseIterable {
    case weak
    case medium
    case strong

    /// The side of a block of the pixelate effect, in image points: on a Retina display the
    /// medium block is 24 pixels. The picture is divided into as many equal blocks as fit, so the
    /// real side is a little less than this when the picture is not a whole number of blocks wide.
    var blockSide: CGFloat {
        switch self {
        case .weak: 8
        case .medium: 12
        case .strong: 20
        }
    }

    /// The radius of the blur, in image points: how far a point of the picture is smeared.
    var blurRadius: CGFloat {
        switch self {
        case .weak: 10
        case .medium: 16
        case .strong: 28
        }
    }
}
