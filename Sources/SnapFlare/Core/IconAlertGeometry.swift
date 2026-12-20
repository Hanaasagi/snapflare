import CoreGraphics

/// Where the alert with the icon in the middle goes on the screen (`IconAlertPanel`).
///
/// It goes where a system alert goes, since it stands in for one: in the middle from left to
/// right, a little above the middle, on the display the mouse is on. That display is where the
/// user's eyes are when a shortcut has just been pressed. Pure values in the coordinates of the
/// screen (the origin at the bottom left, as `NSScreen` and `NSEvent.mouseLocation` have it).
enum IconAlertGeometry {
    /// Where the middle of the alert is, as a part of the height of the usable area, counted
    /// from the bottom: a little above the half, where the eye looks for a dialog.
    static let middleHeight: CGFloat = 0.58

    /// The frame of an alert `size` large on a display whose usable area is `visible` (the part
    /// that the menu bar and the Dock leave): on whole points, in position and in size (a size is
    /// rounded up), so that its edges are sharp, and no larger than the area.
    static func frame(of size: CGSize, in visible: CGRect) -> CGRect {
        let width = min(size.width.rounded(.up), visible.width)
        let height = min(size.height.rounded(.up), visible.height)
        let x = (visible.midX - width / 2).rounded()
        let wanted = (visible.minY + visible.height * middleHeight - height / 2).rounded()
        // Not past the top: an alert that is almost as high as the area has its middle higher than
        // the area has room for. It is never below the bottom, since it is no higher than the area
        // and its middle is above the half.
        let y = min(wanted, visible.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// The frame of an alert `size` large on the display that holds `mouse`, or on the first one
    /// when none does; nil when there are no displays at all. A display is its frame, which the
    /// mouse is looked for in, and the usable area of it, which the alert is put in.
    static func frame(
        of size: CGSize, mouse: CGPoint, displays: [(frame: CGRect, visible: CGRect)]
    ) -> CGRect? {
        guard
            let index = LaunchNoticeGeometry.displayIndex(
                containing: mouse, in: displays.map(\.frame))
        else { return nil }
        return frame(of: size, in: displays[index].visible)
    }
}
