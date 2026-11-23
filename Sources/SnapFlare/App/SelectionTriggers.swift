import AppKit
import os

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
    /// One of those is the system's doing, not the user's. Over a full-screen app, the system
    /// brings the menu bar down when the pointer rests at the top edge of the display, and makes
    /// the app that owns the menu bar the front one for it. After a region session has taken the
    /// front, that is the app that was in front before, and it comes forward with nothing done to
    /// the overlay (L4, 2026-11-23). It does not count while the pointer is at the top edge.
    ///
    /// - Parameters:
    ///   - workspace: Where space changes and app activations are posted.
    ///   - app: Where changes of the displays are posted.
    ///   - queue: Where the notifications are handled. Tests pass nil to have them handled in
    ///     the thread that posts them.
    ///   - activatedPID: The app that came to the front, from its notification.
    ///   - menuBarOwnerPID: The app that owns the menu bar, asked when an app comes to the front.
    ///   - isPointerAtTopEdge: Whether the pointer is at the top edge of a display, asked when an
    ///     app comes to the front.
    @MainActor
    static func notifications(
        workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
        app: NotificationCenter = .default,
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        queue: OperationQueue? = .main,
        activatedPID: @escaping @Sendable (Notification) -> pid_t? = {
            ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                .processIdentifier
        },
        menuBarOwnerPID: @escaping @MainActor () -> pid_t? = {
            NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
        },
        isPointerAtTopEdge: @escaping @MainActor () -> Bool = {
            SelectionGeometry.isAtTopEdge(NSEvent.mouseLocation, of: NSScreen.screens.map(\.frame))
        }
    ) -> SelectionTriggers {
        let watcher = Watcher(
            workspace: workspace, app: app, ownPID: ownPID, queue: queue,
            activatedPID: activatedPID, menuBarOwnerPID: menuBarOwnerPID,
            isPointerAtTopEdge: isPointerAtTopEdge)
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
    private let menuBarOwnerPID: @MainActor () -> pid_t?
    private let isPointerAtTopEdge: @MainActor () -> Bool
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    init(
        workspace: NotificationCenter, app: NotificationCenter, ownPID: pid_t,
        queue: OperationQueue?, activatedPID: @escaping @Sendable (Notification) -> pid_t?,
        menuBarOwnerPID: @escaping @MainActor () -> pid_t?,
        isPointerAtTopEdge: @escaping @MainActor () -> Bool
    ) {
        self.workspace = workspace
        self.app = app
        self.ownPID = ownPID
        self.queue = queue
        self.activatedPID = activatedPID
        self.menuBarOwnerPID = menuBarOwnerPID
        self.isPointerAtTopEdge = isPointerAtTopEdge
    }

    func start(onTrigger: @escaping @MainActor () -> Void) {
        stop()
        let ownPID = ownPID
        let menuBarOwnerPID = menuBarOwnerPID
        let isPointerAtTopEdge = isPointerAtTopEdge
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification, onTrigger: onTrigger)
        observe(app, NSApplication.didChangeScreenParametersNotification, onTrigger: onTrigger)
        observe(workspace, NSWorkspace.didActivateApplicationNotification, onTrigger: onTrigger) {
            pid in
            // This app coming to the front is the session's own doing.
            guard let pid, pid != ownPID else { return false }
            // So is the owner of the menu bar coming forward when the system brings it down.
            return !(pid == menuBarOwnerPID() && isPointerAtTopEdge())
        }
    }

    func stop() {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers = []
    }

    /// Reports `name`, posted by `center`, as a trigger when `matches`, which is told the app that
    /// the notification says came to the front, if it says so.
    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name,
        onTrigger: @escaping @MainActor () -> Void,
        when matches: @escaping @MainActor (_ activated: pid_t?) -> Bool = { _ in true }
    ) {
        let activatedPID = activatedPID
        let token = center.addObserver(forName: name, object: nil, queue: queue) { note in
            let activated = activatedPID(note)
            // Dev builds only (ADR-011): when a session ends without the user having done
            // anything to it, this says what ended it and what the system looked like. A
            // notification that is not a trigger says so too, to show what the session ignored.
            #if DEBUG
                let what = describe(note)
                let kind = note.name
            #endif
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated {
                #if DEBUG
                    let message = "\(what); \(describeSystem(whenHandling: kind))"
                #endif
                guard matches(activated) else {
                    #if DEBUG
                        log.info("session trigger ignored: \(message, privacy: .public)")
                    #endif
                    return
                }
                #if DEBUG
                    log.info("session trigger: \(message, privacy: .public)")
                #endif
                onTrigger()
            }
        }
        observers.append((center, token))
    }
}

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

    /// What a trigger's notification says: its name, and for an app coming to the front, which
    /// app it is.
    private func describe(_ note: Notification) -> String {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        else { return note.name.rawValue }
        return "\(note.name.rawValue) \(describe(app))"
    }

    /// What the system looks like when a trigger comes: the front app, the owner of the menu bar,
    /// where the pointer is, and for a change of the displays where the displays are.
    @MainActor
    private func describeSystem(whenHandling name: Notification.Name) -> String {
        let workspace = NSWorkspace.shared
        var parts = [
            "front \(workspace.frontmostApplication.map { describe($0) } ?? "none")",
            "menu bar \(workspace.menuBarOwningApplication.map { describe($0) } ?? "none")",
            "pointer \(NSEvent.mouseLocation)",
        ]
        if name == NSApplication.didChangeScreenParametersNotification {
            parts += NSScreen.screens.map { "screen \($0.frame) visible \($0.visibleFrame)" }
        }
        return parts.joined(separator: "; ")
    }

    /// An app by name, bundle identifier, process and kind (a menu bar app or a system agent is
    /// not a regular one).
    private func describe(_ app: NSRunningApplication) -> String {
        let policy =
            switch app.activationPolicy {
            case .regular: "regular"
            case .accessory: "accessory"
            case .prohibited: "prohibited"
            @unknown default: "unknown"
            }
        return """
            \(app.localizedName ?? "?") \
            (\(app.bundleIdentifier ?? "-"), pid \(app.processIdentifier), \(policy))
            """
    }
#endif
