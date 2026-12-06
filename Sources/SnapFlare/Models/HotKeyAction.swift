import Foundation

/// What a global shortcut does: it starts one of the captures, or opens the drawer of the recent
/// screenshots (F-013).
///
/// The cases come in the order of the shortcut rows in Settings, which is also the order in which
/// the hot keys are registered at launch. The raw value names the shortcut in the preferences,
/// so the four captures keep the names they had as `ScreenshotCaptureKind`.
enum HotKeyAction: String, CaseIterable, Sendable {
    case region
    case window
    case fullScreen
    /// A long picture of a page that scrolls (F-101).
    case scroll
    /// The drawer of the recent screenshots.
    case recents

    /// The action of the shortcut that starts `kind`.
    init(_ kind: ScreenshotCaptureKind) {
        switch kind {
        case .region: self = .region
        case .window: self = .window
        case .fullScreen: self = .fullScreen
        case .scroll: self = .scroll
        }
    }

    /// The capture that the shortcut starts; nil for the drawer.
    var capture: ScreenshotCaptureKind? {
        switch self {
        case .region: .region
        case .window: .window
        case .fullScreen: .fullScreen
        case .scroll: .scroll
        case .recents: nil
        }
    }

    /// The shortcut the action has until the user changes it; nil when it has none. The captures
    /// have the defaults of `ScreenshotCaptureKind`; the drawer has Control-Option-R.
    var defaultBinding: HotKeyBinding? {
        switch self {
        case .region, .window, .fullScreen, .scroll: capture?.defaultBinding
        case .recents: .recents
        }
    }
}
