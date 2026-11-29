import CoreGraphics

/// Where the frame round the area of a scrolling capture goes (F-101).
///
/// The line runs outside the area, a gap away from it: the pictures of the capture are cut from
/// the area, and a line on its edge could be in them.
enum ScrollRingGeometry {
    /// The room between the area and the line.
    static let gap: CGFloat = 1
    static let lineWidth: CGFloat = 2
    /// The room outside the line, for the soft shadow that sets it off from what is behind it.
    static let halo: CGFloat = 2

    /// How far the window of the frame reaches beyond the area.
    static var reach: CGFloat { gap + lineWidth + halo }

    /// The window of the frame: the area, and the room round it for the line and its halo.
    static func windowFrame(for region: CGRect) -> CGRect {
        region.insetBy(dx: -reach, dy: -reach)
    }

    /// The rectangle along which the middle of the line runs, in a window of `size` that has its
    /// origin at the corner.
    static func lineRect(in size: CGSize) -> CGRect {
        CGRect(origin: .zero, size: size).insetBy(
            dx: halo + lineWidth / 2, dy: halo + lineWidth / 2)
    }
}
