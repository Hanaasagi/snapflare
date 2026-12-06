import AppKit
import os

/// What takes the drawer away without a key of its own: a click outside it, another app coming to
/// the front, another desktop space coming up, the displays changing, the screen locking or going
/// to sleep (F-013 "收起规则"). Closures, so a test of the drawer can fire them by hand.
struct DrawerTriggers {
    enum Reason: Equatable, Sendable {
        case clickedOutside
        case appChanged
        case spaceChanged
        case displaysChanged
        case screenLocked
        case asleep
    }

    /// Starts watching. `isInside` tells whether a point, in screen coordinates, is on the drawer,
    /// which a click is not a trigger for. `onTrigger` is called each time one of them happens,
    /// so it can be called more than once; the drawer closes on the first and ignores the rest.
    var start:
        @MainActor (
            _ isInside: @escaping @MainActor (CGPoint) -> Bool,
            _ onTrigger: @escaping @MainActor (Reason) -> Void
        ) -> Void

    /// Stops watching. Does nothing when nothing is watched.
    var stop: @MainActor () -> Void
}

extension DrawerTriggers {
    /// Starts watching the clicks of the mouse: calls `onClick` with where the pointer is for
    /// each press of a button, in this app and in the others. Returns what stops it.
    typealias ClickMonitor =
        @MainActor (_ onClick: @escaping @MainActor (CGPoint) -> Void) -> @MainActor () -> Void

    /// Watches the system's notifications and clicks.
    ///
    /// A global monitor hears the clicks that go to other apps, a local one those that go to this
    /// app's own windows, which are the drawer, the popover, Settings and the editors; neither
    /// needs a permission (M8.0).
    ///
    /// - Parameters:
    ///   - workspace: Where space changes, app activations and sleep are posted.
    ///   - app: Where changes of the displays are posted.
    ///   - distributed: Where the system says the screen was locked.
    ///   - clicks: Watches the mouse buttons.
    ///   - queue: Where the notifications are handled. Tests pass nil to have them handled in
    ///     the thread that posts them.
    @MainActor
    static func notifications(
        workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
        app: NotificationCenter = .default,
        distributed: NotificationCenter = DistributedNotificationCenter.default(),
        clicks: @escaping ClickMonitor = DrawerTriggers.systemClicks,
        queue: OperationQueue? = .main
    ) -> DrawerTriggers {
        let watcher = Watcher(
            workspace: workspace, app: app, distributed: distributed, clicks: clicks, queue: queue)
        return DrawerTriggers(
            start: { watcher.start(isInside: $0, onTrigger: $1) }, stop: { watcher.stop() })
    }

    /// The system's own notifications and clicks.
    @MainActor static var live: DrawerTriggers { notifications() }

    /// The system tells the clicks of other apps with a global monitor, and those of this app's
    /// own windows with a local one.
    static let systemClicks: ClickMonitor = { onClick in
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { _ in
            MainActor.assumeIsolated { onClick(NSEvent.mouseLocation) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated { onClick(NSEvent.mouseLocation) }
            return event
        }
        return {
            if let global { NSEvent.removeMonitor(global) }
            if let local { NSEvent.removeMonitor(local) }
        }
    }

    /// The name of the notification that says the screen was locked. It is not in a header, but
    /// the system has sent it for as long as there have been lock screens.
    static let screenLocked = Notification.Name("com.apple.screenIsLocked")
}

@MainActor
private final class Watcher {
    private let workspace: NotificationCenter
    private let app: NotificationCenter
    private let distributed: NotificationCenter
    private let clicks: DrawerTriggers.ClickMonitor
    private let queue: OperationQueue?
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var stopClicks: (@MainActor () -> Void)?

    init(
        workspace: NotificationCenter, app: NotificationCenter, distributed: NotificationCenter,
        clicks: @escaping DrawerTriggers.ClickMonitor, queue: OperationQueue?
    ) {
        self.workspace = workspace
        self.app = app
        self.distributed = distributed
        self.clicks = clicks
        self.queue = queue
    }

    func start(
        isInside: @escaping @MainActor (CGPoint) -> Bool,
        onTrigger: @escaping @MainActor (DrawerTriggers.Reason) -> Void
    ) {
        stop()
        // Another app coming to the front, this one included: nothing in the drawer activates
        // the app, so it is the user's doing, or the system's.
        observe(workspace, NSWorkspace.didActivateApplicationNotification, .appChanged, onTrigger)
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification, .spaceChanged, onTrigger)
        observe(workspace, NSWorkspace.willSleepNotification, .asleep, onTrigger)
        observe(workspace, NSWorkspace.screensDidSleepNotification, .asleep, onTrigger)
        observe(
            app, NSApplication.didChangeScreenParametersNotification, .displaysChanged, onTrigger)
        observe(distributed, DrawerTriggers.screenLocked, .screenLocked, onTrigger)
        stopClicks = clicks { point in
            if !isInside(point) { onTrigger(.clickedOutside) }
        }
    }

    func stop() {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers = []
        stopClicks?()
        stopClicks = nil
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name,
        _ reason: DrawerTriggers.Reason,
        _ onTrigger: @escaping @MainActor (DrawerTriggers.Reason) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: queue) { _ in
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated {
                #if DEBUG
                    log.info("drawer trigger: \(String(describing: reason), privacy: .public)")
                #endif
                onTrigger(reason)
            }
        }
        observers.append((center, token))
    }
}

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "drawer")
#endif
