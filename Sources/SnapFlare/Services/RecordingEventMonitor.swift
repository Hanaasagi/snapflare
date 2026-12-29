import AppKit

/// Listens for the key presses and the mouse clicks of this app while the shortcut recorder is
/// recording (F-009).
///
/// A local monitor sees an event before the window and the menu do, and may swallow it. That is
/// what lets ⌘W, ⌘Q and ⌘, be recorded as shortcuts instead of closing the window, quitting or
/// opening Settings again. It only sees events sent to this app, so it needs no permission.
///
/// The system is reached through closures, so a test can see what is installed and removed.
@MainActor
final class RecordingEventMonitor {
    /// Returns the event to let it through, or nil to swallow it.
    typealias Handler = (NSEvent) -> NSEvent?

    private let install: (@escaping Handler) -> Any?
    private let remove: (Any) -> Void
    private var token: Any?

    /// - Parameters:
    ///   - install: Installs a monitor for key presses and mouse clicks; returns what removes it.
    ///   - remove: Removes a monitor that `install` made.
    init(
        install: @escaping (@escaping Handler) -> Any? = { handler in
            NSEvent.addLocalMonitorForEvents(
                matching: [
                    .keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                ],
                handler: handler)
        },
        remove: @escaping (Any) -> Void = { NSEvent.removeMonitor($0) }
    ) {
        self.install = install
        self.remove = remove
    }

    var isRunning: Bool { token != nil }

    /// Starts handing events to `handler`. Does nothing when already started: a second monitor
    /// would handle every key twice.
    func start(_ handler: @escaping Handler) {
        guard token == nil else { return }
        token = install(handler)
    }

    func stop() {
        guard let token else { return }
        remove(token)
        self.token = nil
    }
}
