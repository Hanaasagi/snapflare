import CoreGraphics

/// How strongly a spotlight darkens what is outside it (F-005, M10.1, M10.8): the opacity of the
/// black layer over the picture, as a percentage from 10 to 90 that the user sets by dragging a
/// slider. 35, 55 and 75 are what the three words that came before it stood for, weak, medium and
/// strong.
struct SpotlightDim: Hashable, Sendable {
    /// The least and the most that a spotlight can darken: not so little that it cannot be seen,
    /// and not so much that the picture is gone.
    static let range = 10...90

    static let weak = SpotlightDim(percent: 35)
    static let medium = SpotlightDim(percent: 55)
    static let strong = SpotlightDim(percent: 75)

    /// The three that used to be the whole choice: for a Preview, or a test, that wants a few
    /// dims that differ.
    static let presets = [weak, medium, strong]

    /// The dim in percent, inside `range`.
    let percent: Int

    /// A dim of `percent`; one outside `range` is the nearest end of it.
    init(percent: Int) {
        self.percent = min(max(percent, Self.range.lowerBound), Self.range.upperBound)
    }

    /// How opaque the black layer is, from 0 to 1.
    var opacity: Double { Double(percent) / 100 }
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
