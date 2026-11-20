import AppKit
import CoreGraphics

/// Thin wrapper over the system Screen Recording permission APIs.
///
/// The closures make the type easy to replace in tests and previews; `live` talks to macOS.
struct ScreenRecordingPermission: Sendable {
    /// Reads the current status. Never shows a system prompt.
    var currentStatus: @Sendable () -> ScreenRecordingStatus
    /// Asks macOS to show its permission prompt. Has no effect once the user has answered it.
    var requestAccess: @Sendable () -> Void
    /// Opens System Settings at the Screen Recording pane.
    var openSystemSettings: @Sendable () -> Void
}

extension ScreenRecordingPermission {
    static let live = ScreenRecordingPermission(
        currentStatus: { CGPreflightScreenCaptureAccess() ? .granted : .denied },
        requestAccess: { _ = CGRequestScreenCaptureAccess() },
        openSystemSettings: {
            let pane = "x-apple.systempreferences:com.apple.preference.security"
            if let url = URL(string: pane + "?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    )

    /// A side-effect-free instance for previews and tests that do not count calls.
    static func fixed(_ status: ScreenRecordingStatus) -> ScreenRecordingPermission {
        ScreenRecordingPermission(
            currentStatus: { status },
            requestAccess: {},
            openSystemSettings: {}
        )
    }
}
