import CoreGraphics

/// Where the picture of a window is shown while it is edited in place (F-014, M10.6, ADR-044).
///
/// The picture is the whole window, taken by itself: what is behind it and what is in front of it
/// is not in it, and neither is what is beyond the edge of a display. It is shown over the
/// screen, so the part of the window that another window covers is seen too, and the part that
/// is not on any display is seen when there is room for it. The window itself is not touched.
///
/// - A window that is all on one display is shown where it is.
/// - A window that is not is moved as little as it takes for all of it to be on the display, with
///   room for the bar of tools under it.
/// - A window that is on two displays goes to the display the user clicked it on, to the middle
///   of the room that the display has.
/// - A picture that is larger than the room is made smaller, all in proportion, and is shown in
///   the middle of the room. It is never made larger.
///
/// It is arithmetic on rectangles, so the rules are tested without a screen. Every rectangle and
/// point is in the global coordinates of AppKit, whose origin is the bottom left corner of the
/// primary display and whose y axis points up, as `DisplayInfo.frame` is.
enum WindowPreviewGeometry {
    /// A display, and what is needed to say where a picture goes on it.
    struct Screen: Equatable, Sendable {
        let id: CGDirectDisplayID
        /// The whole display.
        let frame: CGRect
        /// The part of it that is not under the menu bar or the Dock. When it is empty, the
        /// whole display is.
        let usable: CGRect
        /// The pixels to the point.
        let scale: CGFloat
    }

    struct Placement: Equatable, Sendable {
        /// The display the picture is shown on.
        let display: CGDirectDisplayID
        /// Where the picture is shown, with the size that it has there.
        let frame: CGRect
        /// How large it is shown compared to what it is: one, or less.
        let zoom: CGFloat
    }

    /// How near to the edge of the part of a display that can be used a picture may come: the
    /// distance that the bar keeps from it.
    static let margin: CGFloat = QuickEditGeometry.barMargin
    /// What a picture leaves free at the foot of the part of a display that can be used, for the
    /// bar under it: its margin, the bar, and its gap.
    static let barRoom: CGFloat =
        QuickEditGeometry.barMargin + QuickEditGeometry.barHeight + QuickEditGeometry.barGap
    /// How much of a picture has to be on a display for the picture to be on it, in points. A
    /// window that is a hair over the border is on the display that it is on and not on two.
    static let leastOverlap: CGFloat = 1

    /// Where the picture of `window`, which is `pictureSize` large, is shown, for a window that
    /// the user clicked at `click` among `screens`. Nil when there is no display or no picture.
    ///
    /// The picture is hung by the top left corner of the window, which is where it is when it
    /// is not moved. `window` is the frame that the window has on the screen, and the picture
    /// can differ from it by a little.
    static func place(
        window: CGRect, pictureSize size: CGSize, clickedAt click: CGPoint, on screens: [Screen]
    ) -> Placement? {
        guard size.width > 0, size.height > 0, !screens.isEmpty else { return nil }
        let inPlace = CGRect(
            x: window.minX, y: window.maxY - size.height, width: size.width, height: size.height)
        let touched = screens.filter { isOn(inPlace, $0) }

        let target = screen(clickedAt: click, among: touched.isEmpty ? screens : touched)
        if touched.count < 2, target.frame.contains(inPlace) {
            return Placement(display: target.id, frame: inPlace, zoom: 1)
        }

        let room = room(of: target)
        let zoom = min(1, room.width / size.width, room.height / size.height)
        let shown = CGSize(width: size.width * zoom, height: size.height * zoom)
        let origin: CGPoint
        if touched.count >= 2 || zoom < 1 {
            // Where it was is no guide when it is on two displays, and no room is left to move
            // in when it is made smaller: the middle is.
            origin = CGPoint(
                x: room.midX - shown.width / 2, y: room.midY - shown.height / 2)
        } else {
            origin = CGPoint(
                x: min(max(inPlace.minX, room.minX), room.maxX - shown.width),
                y: min(max(inPlace.minY, room.minY), room.maxY - shown.height))
        }
        return Placement(
            display: target.id, frame: CGRect(origin: aligned(origin, on: target), size: shown),
            zoom: zoom)
    }

    /// The room that a picture has on `screen`: the part that can be used, less the margin on
    /// its sides and top, and less what the bar needs at its foot.
    static func room(of screen: Screen) -> CGRect {
        var usable = screen.usable.intersection(screen.frame)
        if usable.isNull || usable.isEmpty { usable = screen.frame }
        let width = usable.width - 2 * margin
        let height = usable.height - margin - barRoom
        // A display that is smaller than the margins have none: all of it is room. (A rectangle
        // does not keep a negative size, so it is the numbers that are looked at.)
        guard width > 0, height > 0 else { return usable }
        return CGRect(
            x: usable.minX + margin, y: usable.minY + barRoom, width: width, height: height)
    }

    // MARK: Helpers

    /// Whether enough of `picture` is on `screen` for it to be on it.
    private static func isOn(_ picture: CGRect, _ screen: Screen) -> Bool {
        let shared = picture.intersection(screen.frame)
        return !shared.isNull && shared.width >= leastOverlap && shared.height >= leastOverlap
    }

    /// The display under `click` among `candidates`, or the nearest one when it is on none.
    private static func screen(clickedAt click: CGPoint, among candidates: [Screen]) -> Screen {
        let displays = candidates.map { DisplayInfo(id: $0.id, frame: $0.frame) }
        let hit = CaptureGeometry.display(containing: click, in: displays)
        return candidates.first { $0.id == hit?.id } ?? candidates[0]
    }

    /// `origin` rounded to a pixel of `screen`, counted from the corner of the display, so a
    /// picture that is shown at its own size has each of its pixels on one of the screen.
    private static func aligned(_ origin: CGPoint, on screen: Screen) -> CGPoint {
        let scale = screen.scale > 0 ? screen.scale : 1
        func snap(_ value: CGFloat, from base: CGFloat) -> CGFloat {
            base + ((value - base) * scale).rounded() / scale
        }
        return CGPoint(
            x: snap(origin.x, from: screen.frame.minX), y: snap(origin.y, from: screen.frame.minY))
    }
}
