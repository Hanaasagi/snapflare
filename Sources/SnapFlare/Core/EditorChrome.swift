import CoreGraphics

/// What the system takes of the top of the editor window for the bar (M10.4, ADR-041): how high
/// the bar is, and how far in from the left edge the traffic lights reach.
///
/// The window has no title bar of its own, only the bar, and the system puts the three traffic
/// lights in the middle of it. How high the bar is and where the lights end depend on the version
/// of the system, so both are measured on the window that is made (`EditorWindowChrome`) and
/// never taken from a constant, except when what was measured cannot be right: a window that was
/// not laid out yet, or a system that does it some other way.
struct EditorChrome: Equatable, Sendable {
    /// The height of the bar, and of the whole top of the window.
    var barHeight: CGFloat
    /// Where the content of the bar starts, from the left edge of the window: past the traffic
    /// lights, and a little more.
    var leadingInset: CGFloat

    /// What macOS 26 gives: the bar of a unified toolbar is 52 points high, and the traffic lights
    /// end at 73, to which `lightsGap` is added. The numbers to use when nothing better is known.
    static let standard = EditorChrome(barHeight: 52, leadingInset: 85)

    /// The room between the last of the traffic lights and the first button of the bar.
    static let lightsGap: CGFloat = 12

    /// What a bar can be high, and what the lights can leave, to be believed.
    static let plausibleBarHeights: ClosedRange<CGFloat> = 30...100
    static let plausibleLeadingInsets: ClosedRange<CGFloat> = 60...140

    /// The chrome of a window whose bar measures `barHeight` points and whose last traffic light
    /// ends `lightsRight` points from the left edge (nil when there is none). A number that
    /// cannot be right is replaced by the standard one, each on its own: the height can be fine
    /// while the lights are not where they were looked for. Both are rounded up to whole points.
    static func measured(barHeight: CGFloat, lightsRight: CGFloat?) -> EditorChrome {
        let height = barHeight.rounded(.up)
        let inset = lightsRight.map { ($0 + lightsGap).rounded(.up) }
        return EditorChrome(
            barHeight: plausibleBarHeights.contains(height) ? height : standard.barHeight,
            leadingInset: inset.flatMap { plausibleLeadingInsets.contains($0) ? $0 : nil }
                ?? standard.leadingInset)
    }
}
