import Combine
import Foundation

/// Observable Screen Recording permission state shared by the menu popover and, later, Settings.
@MainActor
final class PermissionState: ObservableObject {
    @Published private(set) var status: ScreenRecordingStatus
    /// True once the user was sent to the system prompt or Settings and access is still missing.
    /// macOS may require a relaunch before a fresh grant takes effect, so we say so.
    @Published private(set) var showsRestartHint = false

    private let permission: ScreenRecordingPermission

    /// Reading the initial status never shows a system prompt.
    init(permission: ScreenRecordingPermission = .live) {
        self.permission = permission
        self.status = permission.currentStatus()
    }

    /// Re-reads the status. Call it whenever the app becomes active again and before every capture.
    func refresh() {
        status = permission.currentStatus()
        if status == .granted {
            showsRestartHint = false
        }
    }

    /// Triggers the system prompt. Only call this from an explicit user action or a capture attempt.
    func requestAccess() {
        permission.requestAccess()
        refresh()
        if status == .denied {
            showsRestartHint = true
        }
    }

    func openSystemSettings() {
        permission.openSystemSettings()
        if status == .denied {
            showsRestartHint = true
        }
    }
}
