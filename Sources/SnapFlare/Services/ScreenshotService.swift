import Foundation

/// Coordinates screen capture operations (implementation TBD).
struct ScreenshotService: Sendable {
    func capture(kind: ScreenshotCaptureKind) async throws {
        // Placeholder until ScreenCaptureKit / CGWindow integration lands.
        _ = kind
    }
}
