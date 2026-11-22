import AppKit

/// What takes the screen away from a selection session without the user pressing Esc or the right
/// button: another desktop space coming up, the displays changing, and another app coming to the
/// front (F-001, "取消"). Closures, so a session test can fire them by hand.
struct SelectionTriggers {
    /// Starts watching. `onTrigger` is called each time one of them happens, so it can be called
    /// more than once; the session ends on the first and ignores the rest.
    var start: @MainActor (_ onTrigger: @escaping @MainActor () -> Void) -> Void
    /// Stops watching. Does nothing when nothing is watched.
    var stop: @MainActor () -> Void
}

extension SelectionTriggers {
    /// Watches the system's notifications.
    ///
    /// An app other than `ownPID` coming to the front counts, for both kinds of session: a region
    /// session makes this app the front one itself, so that is not a trigger, but anything after
    /// it takes the front from this app; a window session never takes the front, so the first app
    /// to come forward is a change that the user did not mean for the overlay.
    ///
    /// - Parameters:
    ///   - workspace: Where space changes and app activations are posted.
    ///   - app: Where changes of the displays are posted.
    ///   - queue: Where the notifications are handled. Tests pass nil to have them handled in
    ///     the thread that posts them.
    ///   - activatedPID: The app that came to the front, from its notification.
    @MainActor
    static func notifications(
        workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
        app: NotificationCenter = .default,
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        queue: OperationQueue? = .main,
        activatedPID: @escaping @Sendable (Notification) -> pid_t? = {
            ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                .processIdentifier
        }
    ) -> SelectionTriggers {
        let watcher = Watcher(
            workspace: workspace, app: app, ownPID: ownPID, queue: queue,
            activatedPID: activatedPID)
        return SelectionTriggers(
            start: { watcher.start(onTrigger: $0) }, stop: { watcher.stop() })
    }

    /// The system's own notifications.
    @MainActor static var live: SelectionTriggers { notifications() }
}

@MainActor
private final class Watcher {
    private let workspace: NotificationCenter
    private let app: NotificationCenter
    private let ownPID: pid_t
    private let queue: OperationQueue?
    private let activatedPID: @Sendable (Notification) -> pid_t?
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    init(
        workspace: NotificationCenter, app: NotificationCenter, ownPID: pid_t,
        queue: OperationQueue?, activatedPID: @escaping @Sendable (Notification) -> pid_t?
    ) {
        self.workspace = workspace
        self.app = app
        self.ownPID = ownPID
        self.queue = queue
        self.activatedPID = activatedPID
    }

    func start(onTrigger: @escaping @MainActor () -> Void) {
        stop()
        let ownPID = ownPID
        let activatedPID = activatedPID
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification, onTrigger: onTrigger)
        observe(app, NSApplication.didChangeScreenParametersNotification, onTrigger: onTrigger)
        observe(workspace, NSWorkspace.didActivateApplicationNotification, onTrigger: onTrigger) {
            note in
            // This app coming to the front is the session's own doing.
            guard let pid = activatedPID(note) else { return false }
            return pid != ownPID
        }
    }

    func stop() {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers = []
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name,
        onTrigger: @escaping @MainActor () -> Void,
        when matches: @escaping @Sendable (Notification) -> Bool = { _ in true }
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: queue) { note in
            guard matches(note) else { return }
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated { onTrigger() }
        }
        observers.append((center, token))
    }
}
