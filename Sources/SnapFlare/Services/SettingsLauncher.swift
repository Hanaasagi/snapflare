import AppKit

/// Opens the Settings window and gives the keyboard back afterwards (F-009, ADR-016, F-015).
///
/// SnapFlare has no Dock icon and no menu bar of its own, so opening a window is not enough: the
/// window has to be brought forward with the app, or the shortcut recorder never receives a key.
/// And when the window closes, the app stays in front with no window; so the application the user
/// came from is put back in front.
///
/// Which application that is, is known two ways. Opened from the popover (which is parked now),
/// the application in front is the one the user came from, as the popover does not take the focus
/// from it. Opened by opening the app again, the system has made SnapFlare the front application
/// before it says so, and the one the user came from is what `cameFrom` remembers. That holds
/// only when the user was not working in a window of SnapFlare (an editor): then SnapFlare was in
/// front before, and there is no other application to go back to.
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
    private let cameFrom: () -> Application?
    private let isInOwnWindow: () -> Bool
    /// The application the user came from, until the Settings window closes.
    private var previous: Application?

    /// - Parameters:
    ///   - frontmost: The application in front now, if there is one.
    ///   - activateSelf: Brings SnapFlare to the front.
    ///   - isSelfActive: Whether SnapFlare is the application in front.
    ///   - cameFrom: The application that was in front before SnapFlare came to the front, which
    ///     is looked at when SnapFlare is in front already.
    ///   - isInOwnWindow: Whether the user is working in a window of SnapFlare. Then SnapFlare was
    ///     in front before, and `cameFrom` is not who the user came from.
    init(
        frontmost: @escaping () -> Application?, activateSelf: @escaping () -> Void,
        isSelfActive: @escaping () -> Bool, cameFrom: @escaping () -> Application? = { nil },
        isInOwnWindow: @escaping () -> Bool = { false }
    ) {
        self.frontmost = frontmost
        self.activateSelf = activateSelf
        self.isSelfActive = isSelfActive
        self.cameFrom = cameFrom
        self.isInOwnWindow = isInOwnWindow
    }

    /// Opens the window and brings the app forward; from the popover, closes it first.
    ///
    /// - Parameters:
    ///   - dismissPopover: Closes the popover. Only the popover's own view can do it, and nothing
    ///     else has one to close.
    ///   - openSettings: Opens the Settings window, or brings the open one forward.
    func open(dismissPopover: () -> Void = {}, openSettings: () -> Void) {
        // Looked at before anything changes. When SnapFlare itself is in front because the user is
        // in one of its windows, Settings among them, the application remembered from the first
        // time stays; when it is in front because the system brought it there to open Settings,
        // the application it took the front from is the one that `cameFrom` remembers.
        if let front = frontmost() {
            if !front.isThisApp {
                previous = front
            } else if !isInOwnWindow(), let came = cameFrom() {
                previous = came
            }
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

extension SettingsLauncher.Application {
    /// A running application of the system, which is brought forward by letting it take the
    /// front from SnapFlare.
    init(_ running: NSRunningApplication) {
        self.init(
            isThisApp: running.processIdentifier == ProcessInfo.processInfo.processIdentifier,
            isRunning: { !running.isTerminated },
            activate: { running.activate(from: NSRunningApplication.current) })
    }
}

extension SettingsLauncher {
    /// The real applications and windows. `activateSelf` asks for the front the way the selection
    /// session does (`AppFront`): a single `NSApp.activate()` is not reliable when Settings is
    /// opened from the menu bar, whose action is deferred past the user event that asked for it,
    /// so the ask is repeated until the app is actually front. Only then can the window become
    /// key and stay in front; ordering it front alone (the earlier fix) showed it once but left it
    /// behind the active app whenever that one ask was ignored.
    static let live = SettingsLauncher(
        frontmost: { NSWorkspace.shared.frontmostApplication.map { Application($0) } },
        activateSelf: { AppFront.ask() },
        isSelfActive: { NSApp.isActive },
        cameFrom: {
            FrontApplicationTracker.live.lastOtherPID
                .flatMap { NSRunningApplication(processIdentifier: $0) }
                .map { Application($0) }
        },
        isInOwnWindow: { NSApp.keyWindow != nil })
}
