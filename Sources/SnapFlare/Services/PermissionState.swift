import Combine
import Foundation

/// How the permission state starts the permission guide (F-017), and whether it may.
struct PermissionGuideLink {
    /// Whether the guide may start. It may not where the app is not installed: in a read-only
    /// disk image, or in a place that macOS has made up for it (F-016). A permission that is
    /// given there may not be the one that the copy in Applications, which is used every day,
    /// has.
    var isAvailable: @MainActor () -> Bool
    /// Starts the guide: it looks for the window of System Settings, and puts the card beside it.
    var begin: @MainActor () -> Void
}

/// Observable Screen Recording permission state shared by the menu popover and, later, Settings.
@MainActor
final class PermissionState: ObservableObject {
    @Published private(set) var status: ScreenRecordingStatus
    /// True once the user was sent to the system prompt or Settings and access is still missing.
    /// macOS may require a relaunch before a fresh grant takes effect, so we say so.
    @Published private(set) var showsRestartHint = false

    private let permission: ScreenRecordingPermission
    private let guide: PermissionGuideLink?

    /// Reading the initial status never shows a system prompt.
    /// - Parameter guide: The permission guide, which opening System Settings starts when it can.
    ///   None, as in a preview, opens System Settings and nothing more.
    init(permission: ScreenRecordingPermission = .live, guide: PermissionGuideLink? = nil) {
        self.permission = permission
        self.guide = guide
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

    /// What the user asks for when they ask for System Settings (F-017).
    ///
    /// With the permission missing, and the guide there and allowed to start, this first asks for
    /// the permission, which puts the app in the list of System Settings, and silently once it has
    /// been answered; then opens System Settings at that list; then starts the guide, which puts a
    /// card beside the window. The order is the one that works: the list has the app when the
    /// window opens. With the permission there, or where the guide may not start, it only opens
    /// System Settings.
    ///
    /// - Parameter afterRefusal: The ask comes from a capture that macOS refused. The permission
    ///   is missing then, though the reading says it is there (`PermissionRefusal`), so it is
    ///   taken as missing, and the guide starts.
    func openSystemSettings(afterRefusal: Bool = false) {
        refresh()
        if status != .granted || afterRefusal, let guide, guide.isAvailable() {
            requestAccess()
            permission.openSystemSettings()
            guide.begin()
            return
        }
        permission.openSystemSettings()
        if status == .denied {
            showsRestartHint = true
        }
    }
}
