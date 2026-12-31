import CoreGraphics

/// How large a step marker is (F-005, M12.3): the diameter of its circle in image points, which
/// the user sets by dragging a block slider that counts in points. 20, 28 and 40 are the small,
/// medium and large that the three fixed widths were before the slider; medium is what a new
/// marker starts at. The digit inside is half the diameter (`StepCounter`).
struct StepSize: Hashable, Sendable {
    /// The least and the most a marker can be: small enough to sit beside a line of writing, and
    /// large enough to read across a room.
    static let range = 16...96

    static let small = StepSize(points: 20)
    static let medium = StepSize(points: 28)
    static let large = StepSize(points: 40)

    /// The three that used to be the whole choice: for a Preview, or a test, that wants a few
    /// sizes that differ.
    static let presets = [small, medium, large]

    /// The diameter in image points, inside `range`.
    let points: Int

    /// A size of `points`; one outside `range` is the nearest end of it.
    init(points: Int) {
        self.points = min(max(points, Self.range.lowerBound), Self.range.upperBound)
    }

    /// The diameter as a length, for the geometry that draws and hits the marker.
    var diameter: CGFloat { CGFloat(points) }
}
