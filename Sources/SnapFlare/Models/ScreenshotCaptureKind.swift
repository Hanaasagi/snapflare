import Foundation

/// Describes the type of screenshot the user intends to capture.
enum ScreenshotCaptureKind: String, Codable, CaseIterable, Sendable {
    case fullScreen
    case region
    case window
}
