import Foundation

/// Decides what the app does when the user opens it again. See F-015.
///
/// With no icon in the menu bar and none in the Dock, opening SnapFlare again from Spotlight,
/// Finder or the Dock is the way to Settings. The system says so to the app whether or not a
/// window is open (`hasVisibleWindows` cannot be trusted for an app like this one), so this does
/// not ask: it opens Settings, which brings the window forward when it is open already.
///
/// While a capture is going on it does not. A window that comes up over the selection of a region
/// takes the keyboard from the selection, and the user who opened the app again in the middle of
/// a capture did not mean to end it. Settings waits until the capture is over, and then opens
/// once, however many times the app was opened in the meantime.
@MainActor
final class ReopenRouter {
    private let isCapturing: @MainActor () -> Bool
    private let openSettings: @MainActor () -> Void
    /// Whether the user has asked for Settings and it has not been shown yet.
    private var isWaiting = false

    /// - Parameters:
    ///   - isCapturing: Whether a capture is going on, asked each time.
    ///   - openSettings: Opens the Settings window, or brings it forward.
    init(
        isCapturing: @escaping @MainActor () -> Bool,
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.isCapturing = isCapturing
        self.openSettings = openSettings
    }

    /// The system says the user opened the app again.
    func reopened() {
        guard !isCapturing() else {
            isWaiting = true
            return
        }
        isWaiting = false
        openSettings()
    }

    /// A capture is over, whether it ended in a screenshot or was cancelled. Shows Settings if
    /// the user asked for it in the meantime. Safe to call when nothing waits, or when another
    /// capture is going on already (a second press of the shortcut is ignored, and its call
    /// finds the first one still running).
    func captureEnded() {
        guard isWaiting, !isCapturing() else { return }
        isWaiting = false
        openSettings()
    }
}
