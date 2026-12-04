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
    /// The window and the scrolling captures have none: the region capture reaches both (F-012),
    /// a window by a click on the one the mouse rests on and the scrolling capture with Space,
    /// so a shortcut of their own is an extra that the user may set.
    var defaultBinding: HotKeyBinding? {
        switch self {
        case .region: .region
        case .window: nil
        case .fullScreen: .fullScreen
        case .scroll: nil
        }
    }
}
