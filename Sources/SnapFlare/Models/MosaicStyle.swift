import CoreGraphics

/// What a mosaic does to the picture under it (F-005). The raw value is the name the catalog
/// uses: `editor.effect.<raw value>`.
enum MosaicEffect: String, Sendable, CaseIterable {
    /// Blocks of one color each.
    case pixelate
    /// The picture, smeared.
    case blur
}

/// How strong a mosaic is (F-005, M10.8): a percentage from 25 to 100, which the user sets by
/// dragging a slider. 25, 50 and 80 are what the three words that came before it stood for, weak,
/// medium and strong, and they make the same blocks and the same blur that those did.
struct MosaicStrength: Hashable, Sendable {
    /// The least and the most that a mosaic can be.
    static let range = 25...100

    static let weak = MosaicStrength(percent: 25)
    static let medium = MosaicStrength(percent: 50)
    static let strong = MosaicStrength(percent: 80)

    /// The three that used to be the whole choice: for a Preview, or a test, that wants a few
    /// strengths that differ.
    static let presets = [weak, medium, strong]

    /// The strength in percent, inside `range`.
    let percent: Int

    /// A strength of `percent`; one outside `range` is the nearest end of it.
    init(percent: Int) {
        self.percent = min(max(percent, Self.range.lowerBound), Self.range.upperBound)
    }

    /// A strength at which the sizes are as given.
    private struct Anchor {
        let percent: Double
        let blockSide: CGFloat
        let blurRadius: CGFloat
    }

    /// Where the size of a block and the radius of a blur bend as the strength grows: between two
    /// of these they change in a straight line. The first three are the three words of old.
    private static let anchors = [
        Anchor(percent: 25, blockSide: 8, blurRadius: 10),
        Anchor(percent: 50, blockSide: 12, blurRadius: 16),
        Anchor(percent: 80, blockSide: 20, blurRadius: 28),
        Anchor(percent: 100, blockSide: 28, blurRadius: 40),
    ]

    /// The side of a block of the pixelate effect, in image points: on a Retina display the
    /// medium block is 24 pixels. The picture is divided into as many equal blocks as fit, so the
    /// real side is a little less than this when the picture is not a whole number of blocks wide.
    var blockSide: CGFloat { size { $0.blockSide } }

    /// The radius of the blur, in image points: how far a point of the picture is smeared.
    var blurRadius: CGFloat { size { $0.blurRadius } }

    /// The size that `pick` takes from the anchors on each side of this strength, in the straight
    /// line between them.
    private func size(_ pick: (Anchor) -> CGFloat) -> CGFloat {
        let anchors = Self.anchors
        let at = Double(percent)
        for index in 1..<anchors.count where at <= anchors[index].percent {
            let (low, high) = (anchors[index - 1], anchors[index])
            let share = CGFloat((at - low.percent) / (high.percent - low.percent))
            return pick(low) + (pick(high) - pick(low)) * share
        }
        return pick(anchors[anchors.count - 1])
    }
}
