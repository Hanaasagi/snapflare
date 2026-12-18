import AppKit

/// Remembers the application the user was working in before SnapFlare came to the front. See
/// F-015.
///
/// SnapFlare has no window of its own to start from, so the user reaches Settings by opening the
/// app again from Spotlight, Finder or the Dock. The system makes SnapFlare the front application
/// before it tells it so, and by then the application the user came from is already behind it:
/// asking who is in front gets SnapFlare. `SettingsLauncher` needs that application to give the
/// keyboard back to it when Settings closes, so it is remembered as it goes by.
///
/// Only a regular application counts, one that has a Dock icon and windows the user works in.
/// Spotlight and the other helpers of the system come to the front for a moment on the way to
/// SnapFlare, and giving the keyboard to one of them would bring it up again.
///
/// The application in front when the tracker starts counts as well, though nothing announces it:
/// the app is started from a terminal or at login and the user stays in what they were doing, so
/// no application comes to the front until Settings is opened.
@MainActor
final class FrontApplicationTracker {
    private let workspace: NotificationCenter
    private let ownPID: pid_t
    private let queue: OperationQueue?
    private let activatedPID: @Sendable (Notification) -> pid_t?
    private let isRegular: @MainActor (pid_t) -> Bool
    private let frontPID: @MainActor () -> pid_t?
    private var token: (any NSObjectProtocol)?

    /// The process of the last application other than SnapFlare that came to the front, or nil
    /// when none has since the tracker started.
    private(set) var lastOtherPID: pid_t?

    /// - Parameters:
    ///   - workspace: Where the activations of applications are posted.
    ///   - queue: Where the notifications are handled. Tests pass nil to have them handled in the
    ///     thread that posts them.
    ///   - activatedPID: The application that came to the front, from its notification.
    ///   - isRegular: Whether a process is a regular application.
    ///   - frontPID: The application in front now.
    init(
        workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        queue: OperationQueue? = .main,
        activatedPID: @escaping @Sendable (Notification) -> pid_t? = {
            ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                .processIdentifier
        },
        isRegular: @escaping @MainActor (pid_t) -> Bool = {
            NSRunningApplication(processIdentifier: $0)?.activationPolicy == .regular
        },
        frontPID: @escaping @MainActor () -> pid_t? = {
            NSWorkspace.shared.frontmostApplication?.processIdentifier
        }
    ) {
        self.workspace = workspace
        self.ownPID = ownPID
        self.queue = queue
        self.activatedPID = activatedPID
        self.isRegular = isRegular
        self.frontPID = frontPID
    }

    /// Starts watching. Does nothing when it is watching already.
    func start() {
        guard token == nil else { return }
        let activatedPID = activatedPID
        token = workspace.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: queue
        ) { [weak self] note in
            let pid = activatedPID(note)
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated { self?.activated(pid) }
        }
        activated(frontPID())
    }

    /// Stops watching. What was remembered stays.
    func stop() {
        guard let token else { return }
        workspace.removeObserver(token)
        self.token = nil
    }

    private func activated(_ pid: pid_t?) {
        guard let pid, pid != ownPID, isRegular(pid) else { return }
        lastOtherPID = pid
    }
}

extension FrontApplicationTracker {
    /// The tracker of the app, which watches the system's notifications once it is started.
    static let live = FrontApplicationTracker()
}
