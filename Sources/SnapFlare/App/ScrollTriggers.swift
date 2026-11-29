import AppKit
import os

/// What takes the screen from under a scrolling capture without the user pressing a button:
/// the displays changing (F-101). Closures, so a session test can fire it by hand.
///
/// Unlike a selection session, a scrolling capture does not end when another app comes to the
/// front or another desktop space comes up: the user is working in another app on purpose, and
/// the pictures say if the page they scroll is not the one that was chosen.
struct ScrollTriggers {
    /// Starts watching. `onTrigger` is called each time the displays change, so it can be called
    /// more than once; the session ends on the first and ignores the rest.
    var start: @MainActor (_ onTrigger: @escaping @MainActor () -> Void) -> Void
    /// Stops watching. Does nothing when nothing is watched.
    var stop: @MainActor () -> Void
}

extension ScrollTriggers {
    /// Watches `center` for a change of the displays: one that comes or goes, or one that has
    /// another size, another scale or another place.
    ///
    /// - Parameters:
    ///   - center: Where the change is posted.
    ///   - queue: Where the notification is handled. Tests pass nil to have it handled in the
    ///     thread that posts it.
    @MainActor
    static func notifications(
        center: NotificationCenter = .default, queue: OperationQueue? = .main
    ) -> ScrollTriggers {
        let watcher = DisplayWatcher(center: center, queue: queue)
        return ScrollTriggers(
            start: { watcher.start(onTrigger: $0) }, stop: { watcher.stop() })
    }

    /// The system's own notification.
    @MainActor static var live: ScrollTriggers { notifications() }
}

@MainActor
private final class DisplayWatcher {
    private let center: NotificationCenter
    private let queue: OperationQueue?
    private var token: (any NSObjectProtocol)?

    init(center: NotificationCenter, queue: OperationQueue?) {
        self.center = center
        self.queue = queue
    }

    func start(onTrigger: @escaping @MainActor () -> Void) {
        stop()
        token = center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: queue
        ) { _ in
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated {
                #if DEBUG
                    log.info("scroll trigger: the displays changed")
                #endif
                onTrigger()
            }
        }
    }

    func stop() {
        if let token { center.removeObserver(token) }
        token = nil
    }
}

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "scroll")
#endif
