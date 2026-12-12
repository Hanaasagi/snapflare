import CoreGraphics

/// What the choice of the window that holds the wallpaper needs to know about a window of the
/// screen (F-005, M10.3): where it comes from and where it is.
struct WallpaperWindow: Equatable, Sendable {
    let id: CGWindowID
    /// The bundle identifier of the app that has the window.
    let ownerBundleID: String?
    let title: String?
    /// In points, with the origin at the top left of the main display, as the displays are.
    let frame: CGRect
    /// The level of the window: where it is in the stack, the desktop being at the bottom.
    let layer: Int
    let isOnScreen: Bool
}

/// Which of the windows of the screen holds the wallpaper of a display.
///
/// There is no call that gives the wallpaper. What a Mac shows behind everything is a window of
/// its own, owned by the Dock, named `Wallpaper-` and something that changes with every login,
/// as large as the display and at the very bottom of the stack; a capture of that window alone is
/// the wallpaper as it looks, whatever kind it is. It is how the system does it, not a promise:
/// when no window fits, there is no wallpaper to be had, and that is an answer, not an error.
///
/// Other windows are there that look like it and are not: the black backdrop of a full screen
/// app (it is the Window Server's), the wallpaper of a Space that is not shown (not on screen).
enum WallpaperWindowChoice {
    static let ownerBundleID = "com.apple.dock"
    static let titlePrefix = "Wallpaper-"
    /// How far, in points, an edge of the window may be from the edge of the display: the frames
    /// are rounded differently.
    static let tolerance: CGFloat = 2

    /// The window in `windows` that holds the wallpaper of the display whose frame is `display`;
    /// of several that fit, the first. Nil when there is none.
    ///
    /// - Parameter highestLayer: The highest level a wallpaper can be at: the level of the icons
    ///   of the desktop, which are above it. Wallpaper is at the bottom, below anything the user
    ///   works in, and the exact number is the system's.
    static func choose(
        from windows: [WallpaperWindow], on display: CGRect, highestLayer: Int
    ) -> WallpaperWindow? {
        windows.first { window in
            window.ownerBundleID == ownerBundleID
                && window.title?.hasPrefix(titlePrefix) == true
                && window.isOnScreen
                && window.layer <= highestLayer
                && covers(display, with: window.frame)
        }
    }

    /// Whether `frame` is the frame of `display`, give or take `tolerance` at each edge.
    static func covers(_ display: CGRect, with frame: CGRect) -> Bool {
        abs(frame.minX - display.minX) <= tolerance && abs(frame.minY - display.minY) <= tolerance
            && abs(frame.maxX - display.maxX) <= tolerance
            && abs(frame.maxY - display.maxY) <= tolerance
    }
}
