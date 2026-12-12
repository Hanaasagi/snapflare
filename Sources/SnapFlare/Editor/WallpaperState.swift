import CoreGraphics

/// What an editor window knows of the wallpaper (F-005, M10.3): the picture that the background
/// "Desktop Picture" is drawn from. It is got when the panel of the decoration opens, held in the
/// window and nowhere else, and gone with it.
enum WallpaperState: Equatable {
    /// Nobody has asked for it yet.
    case notAsked
    /// It is on its way. What was got before, if anything, is still what is drawn.
    case fetching(previous: CGImage?)
    case ready(CGImage)
    /// There is none to be had: no permission, no window that holds it, or the capture failed.
    /// What the panel says then is a line in the panel and nothing else.
    case unavailable

    /// The picture that is drawn, if there is one.
    var image: CGImage? {
        switch self {
        case .ready(let image): image
        case .fetching(let previous): previous
        case .notAsked, .unavailable: nil
        }
    }

    /// Whether it is on its way and there is nothing to show meanwhile.
    var isFetchingWithoutPicture: Bool {
        if case .fetching(let previous) = self { return previous == nil }
        return false
    }

    /// The pictures are the same picture, not the same pixels.
    static func == (left: WallpaperState, right: WallpaperState) -> Bool {
        switch (left, right) {
        case (.notAsked, .notAsked), (.unavailable, .unavailable): true
        case (.ready(let one), .ready(let other)): one === other
        case (.fetching(let one), .fetching(let other)): one === other
        default: false
        }
    }
}

/// How the window gets the wallpaper of the screen it is on: the picture, or nil when there is
/// none to be had. The window controller makes it from `WallpaperCapture`.
typealias WallpaperSource = @MainActor () async -> CGImage?
