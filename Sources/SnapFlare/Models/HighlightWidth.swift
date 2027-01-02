import CoreGraphics

/// How wide the band of a highlighter is (F-005, M12.7): its reach across the stroke, in image
/// points, which the user sets by dragging a block slider that counts in points. 14, 20 and 32
/// are the small, medium and large presets; medium is what a new band starts at — a line of
/// writing with a little room above and below it.
struct HighlightWidth: Hashable, Sendable {
    /// The least and the most a band can be: thin enough to underline small writing, wide enough
    /// to mark a heading or a whole row.
    static let range = 8...64

    static let small = HighlightWidth(points: 14)
    static let medium = HighlightWidth(points: 20)
    static let large = HighlightWidth(points: 32)

    /// A few widths that differ, for a Preview or a test.
    static let presets = [small, medium, large]

    /// The width in image points, inside `range`.
    let points: Int

    /// A width of `points`; one outside `range` is the nearest end of it.
    init(points: Int) {
        self.points = min(max(points, Self.range.lowerBound), Self.range.upperBound)
    }

    /// The width as a length, for the geometry that draws and hits the band.
    var height: CGFloat { CGFloat(points) }
}
