import AppKit

/// Opens the Settings window from the popover and gives the keyboard back afterwards
/// (F-009, ADR-016).
///
/// SnapFlare has no Dock icon and no menu bar of its own, so opening a window is not enough: the
/// window has to be brought forward with the app, or the shortcut recorder never receives a key.
/// And when the window closes, the app stays in front with no window; so the application the user
/// came from, which the popover does not take the focus from, is put back in front.
///
/// The system is reached through closures, so a test records the order instead of opening windows
/// and switching applications.
@MainActor
final class SettingsLauncher {
    /// An application that can be brought back to the front.
    struct Application {
        /// Whether this is SnapFlare itself.
        var isThisApp: Bool
        /// False once the application has quit.
        var isRunning: () -> Bool
        var activate: () -> Void
    }

    private let frontmost: () -> Application?
    private let activateSelf: () -> Void
    private let isSelfActive: () -> Bool
    /// The application the user came from, until the Settings window closes.
    private var previous: Application?

    /// - Parameters:
    ///   - frontmost: The application in front now, if there is one.
    ///   - activateSelf: Brings SnapFlare to the front.
    ///   - isSelfActive: Whether SnapFlare is the application in front.
    init(
        frontmost: @escaping () -> Application?, activateSelf: @escaping () -> Void,
        isSelfActive: @escaping () -> Bool
    ) {
        self.frontmost = frontmost
        self.activateSelf = activateSelf
        self.isSelfActive = isSelfActive
    }

    /// The "Settings…" button: closes the popover, opens the window, brings the app forward.
    ///
    /// - Parameters:
    ///   - dismissPopover: Closes the popover. Only the popover's own view can do it.
    ///   - openSettings: Opens the Settings window, or brings the open one forward.
    func open(dismissPopover: () -> Void, openSettings: () -> Void) {
        // Looked at before anything changes. When SnapFlare itself is in front, because the window
        // is open already, the application remembered from the first time stays.
        if let front = frontmost(), !front.isThisApp {
            previous = front
        }
        dismissPopover()
        openSettings()
        activateSelf()
    }

    /// The Settings window has closed. Puts the application the user came from back in front,
    /// unless the user has gone elsewhere in the meantime: taking the focus then would take it
    /// from the application the user is working in.
    func settingsClosed() {
        defer { previous = nil }
        guard isSelfActive(), let previous, previous.isRunning() else { return }
        previous.activate()
    }
}

extension SettingsLauncher {
    /// The real applications and windows.
    static let live = SettingsLauncher(
        frontmost: {
            NSWorkspace.shared.frontmostApplication.map { application in
                Application(
                    isThisApp: application.processIdentifier
                        == ProcessInfo.processInfo.processIdentifier,
                    isRunning: { !application.isTerminated },
                    activate: { application.activate(from: NSRunningApplication.current) })
            }
        },
        activateSelf: { NSApp.activate() },
        isSelfActive: { NSApp.isActive })
}
