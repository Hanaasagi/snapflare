import AppKit
import OSLog

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "editor")
#endif

/// Opens editor windows and gives the keyboard back afterwards (F-005, ADR-018), the way
/// `SettingsLauncher` does for the Settings window.
///
/// SnapFlare has no Dock icon, so opening a window is not enough: the app has to come forward
/// with it, or the editor never receives a key. And when the last editor closes the app stays in
/// front with no window, so the application the user came from is put back in front.
///
/// Each window remembers the application that was in front when it opened. An editor that opens
/// while SnapFlare itself is in front, because another editor is, came from where that one did.
///
/// The system is reached through closures, so a test records the order instead of opening windows
/// and switching applications.
@MainActor
final class EditorLauncher {
    typealias Application = SettingsLauncher.Application

    private struct Entry {
        let id: Int
        /// Whatever the window is made of. The launcher keeps it alive until the window closes.
        let window: AnyObject
        let previous: Application?
    }

    private let frontmost: () -> Application?
    private let activateSelf: () -> Void
    private let isSelfActive: () -> Bool
    private let openWindow: (Shot, Int, @escaping () -> Void) -> AnyObject
    private var windows: [Entry] = []
    /// The application each editor that still waits for its screenshot came from, oldest first.
    /// `beginOpening` adds one; `open` or `abandonOpening` takes the oldest away.
    private var waiting: [Application?] = []
    private var nextID = 0

    /// - Parameters:
    ///   - frontmost: The application in front now, if there is one.
    ///   - activateSelf: Brings SnapFlare to the front.
    ///   - isSelfActive: Whether SnapFlare is the application in front.
    ///   - openWindow: Opens an editor window for a screenshot and returns what it is made of. It
    ///     is told how many editors are open already, and a function to call when this one closes.
    init(
        frontmost: @escaping () -> Application?, activateSelf: @escaping () -> Void,
        isSelfActive: @escaping () -> Bool,
        openWindow: @escaping (Shot, Int, @escaping () -> Void) -> AnyObject
    ) {
        self.frontmost = frontmost
        self.activateSelf = activateSelf
        self.isSelfActive = isSelfActive
        self.openWindow = openWindow
    }

    /// Opens a new editor for `shot`, in front of everything, with the keyboard.
    func open(_ shot: Shot) {
        // An editor that began opening has looked already, before SnapFlare came forward.
        let previous = waiting.isEmpty ? cameFrom() : waiting.removeFirst()
        let id = nextID
        nextID += 1
        let window = openWindow(shot, windows.count) { [weak self] in
            self?.windowClosed(id)
        }
        windows.append(Entry(id: id, window: window, previous: previous))
        activateSelf()
    }

    /// An editor is going to open, but its screenshot has to be read first, which takes a moment.
    /// Brings SnapFlare forward now, while the click that asked for the editor is still being
    /// handled: the system lets an app come forward for a click, but not for what the app does a
    /// moment after one, so the window of an editor that waited for its screenshot stayed behind
    /// the other windows (L4, 2026-11-24). `open` follows, or `abandonOpening` if it cannot.
    func beginOpening() {
        // Looked at before anything changes.
        waiting.append(cameFrom())
        activateSelf()
    }

    /// The screenshot could not be read, so the editor that `beginOpening` announced will not
    /// open. Gives the focus back like the last editor does when it closes.
    func abandonOpening() {
        guard !waiting.isEmpty else { return }
        giveFocusBack(to: waiting.removeFirst())
    }

    /// The application in front now, or, when SnapFlare itself is in front because another editor
    /// is or is about to be, the one that editor came from.
    private func cameFrom() -> Application? {
        if let front = frontmost(), !front.isThisApp { return front }
        return waiting.last.flatMap { $0 } ?? windows.last?.previous
    }

    /// An editor window has closed. When it was the last one, puts the application it came from
    /// back in front, unless the user has gone elsewhere in the meantime: taking the focus then
    /// would take it from the application the user is working in.
    private func windowClosed(_ id: Int) {
        guard let index = windows.firstIndex(where: { $0.id == id }) else { return }
        giveFocusBack(to: windows.remove(at: index).previous)
    }

    /// Only when no editor is open or on its way: the next one brings SnapFlare forward again, and
    /// the focus would go there and back for nothing.
    private func giveFocusBack(to previous: Application?) {
        guard windows.isEmpty, waiting.isEmpty, isSelfActive(), let previous, previous.isRunning()
        else { return }
        previous.activate()
    }
}

extension EditorLauncher {
    /// The real applications. `openWindow` makes the window.
    static func live(
        openWindow: @escaping (Shot, Int, @escaping () -> Void) -> AnyObject
    ) -> EditorLauncher {
        EditorLauncher(
            frontmost: {
                NSWorkspace.shared.frontmostApplication.map { application in
                    Application(
                        isThisApp: application.processIdentifier
                            == ProcessInfo.processInfo.processIdentifier,
                        isRunning: { !application.isTerminated },
                        activate: { application.activate(from: NSRunningApplication.current) })
                }
            },
            activateSelf: {
                #if DEBUG
                    logActivation("requested")
                #endif
                NSApp.activate()
                #if DEBUG
                    // The request is not a promise: what the system made of it shows a moment later.
                    Task {
                        try? await Task.sleep(for: .milliseconds(300))
                        logActivation("300 ms after the request")
                    }
                #endif
            },
            isSelfActive: { NSApp.isActive },
            openWindow: openWindow)
    }

    #if DEBUG
        /// Dev builds only (ADR-011). `NSApp.isActive` is what the app believes; the other two are
        /// what the system says, and they differ while the popover is open: it is a panel that
        /// takes the keyboard without the app coming forward.
        @MainActor private static func logActivation(_ moment: String) {
            let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"
            log.info(
                """
                activation \(moment, privacy: .public): the app thinks it is active: \(NSApp.isActive), \
                the system thinks so: \(NSRunningApplication.current.isActive), \
                the application in front: \(front, privacy: .public)
                """)
        }
    #endif
}
