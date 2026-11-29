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

    /// The shortcut the kind has until the user changes it.
    var defaultBinding: HotKeyBinding {
        switch self {
        case .region: .region
        case .window: .window
        case .fullScreen: .fullScreen
        case .scroll: .scroll
        }
    }
}
