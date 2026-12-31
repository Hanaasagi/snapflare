import AppKit
import OSLog

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "app")
#endif

/// Asking the system to bring this app to the front, reliably (F-001, F-015, F-022).
///
/// One ask is not always enough. A request made while a menu is still finishing its tracking is
/// ignored, and a request made after the action was deferred to the next turn of the main loop
/// (so it no longer rides the user event that asked for it) may be ignored too. The caller then
/// runs in the background: a selection session cannot change the cursor, and a Settings window
/// ordered front cannot become key and is pushed back behind the active app. So the ask is made
/// again shortly after if it did not land. Nothing happens when it did — the ordinary case of a
/// session started by a shortcut, or Settings opened by opening the app again (the system has
/// already made the app front by then).
///
/// It lives in `Services` so both the selection session (`App`) and the Settings launcher
/// (`Services`) ask the same way; it was `SelectionFront` when only the selection used it.
@MainActor
enum AppFront {
    /// How long to wait before looking whether the app got the front.
    static let wait: Duration = .milliseconds(60)
    /// How many times it asks again. Three, so a caller that never gets the front gives up
    /// asking after about a fifth of a second instead of trying for ever.
    static let attempts = 3

    static func ask() {
        NSApp.activate()
        Task { @MainActor in
            for attempt in 1...attempts {
                try? await Task.sleep(for: wait)
                guard !NSRunningApplication.current.isActive else { return }
                #if DEBUG
                    log.info(
                        "the front did not come on ask \(attempt, privacy: .public); asking again")
                #endif
                NSApp.activate()
            }
        }
    }
}
