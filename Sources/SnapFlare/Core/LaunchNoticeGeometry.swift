import CoreGraphics

/// Where the notice that says SnapFlare is running goes. See F-015.
///
/// It is at the top, in the middle, of the display the mouse is on: that is where the eyes are of
/// someone who has just started the app. Pure values in the coordinates of the screen (the
/// origin at the bottom left, as `NSScreen` and `NSEvent.mouseLocation` have it).
enum LaunchNoticeGeometry {
    /// How far under the top of the usable area of a display (which is under the menu bar) the
    /// notice is, in points.
    static let topInset: CGFloat = 24

    /// Which of `frames`, the frames of the displays, holds `point`: the first one when none
    /// does (a point on the far edge of a frame is outside it), and nil when there are no
    /// displays at all.
    static func displayIndex(containing point: CGPoint, in frames: [CGRect]) -> Int? {
        guard !frames.isEmpty else { return nil }
        return frames.firstIndex { $0.contains(point) } ?? 0
    }

    /// The frame of a notice `size` large on a display whose usable area is `visible`: in the
    /// middle and `topInset` under the top, on whole points, in position and in size (a size is
    /// rounded up), so that its edges are sharp, and no larger than the area.
    static func frame(of size: CGSize, in visible: CGRect) -> CGRect {
        let width = min(size.width.rounded(.up), visible.width)
        let height = min(size.height.rounded(.up), visible.height)
        let x = (visible.midX - width / 2).rounded()
        let y = max(visible.minY, (visible.maxY - topInset - height).rounded())
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
