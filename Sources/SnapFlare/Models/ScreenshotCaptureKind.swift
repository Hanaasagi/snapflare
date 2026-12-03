import Foundation

/// Describes the type of screenshot the user intends to capture.
///
/// The cases come in the order of the shortcut rows in Settings, which is also the order in which
/// the hot keys are registered at launch.
enum ScreenshotCaptureKind: String, Codable, CaseIterable, Sendable {
    case region
    case window
    case fullScreen
    /// A long picture of a page that scrolls (F-101).
    case scroll

    /// The shortcut the kind has until the user changes it; nil when it has none.
    ///
    /// The scrolling capture has none: the region capture reaches it with Space (F-012), so a
    /// shortcut of its own is an extra that the user may set.
    var defaultBinding: HotKeyBinding? {
        switch self {
        case .region: .region
        case .window: .window
        case .fullScreen: .fullScreen
        case .scroll: nil
        }
    }

    /// Whether the region capture also reaches this one, so that its own shortcut only goes
    /// straight to it. Settings lists these apart, as optional direct shortcuts (F-012).
    var isDirectEntry: Bool {
        self == .scroll
    }
}
