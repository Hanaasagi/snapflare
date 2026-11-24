import AppKit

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
        // Looked at before anything changes. When SnapFlare itself is in front, because another
        // editor is, this one came from the same place.
        let previous: Application?
        if let front = frontmost(), !front.isThisApp {
            previous = front
        } else {
            previous = windows.last?.previous
        }
        let id = nextID
        nextID += 1
        let window = openWindow(shot, windows.count) { [weak self] in
            self?.windowClosed(id)
        }
        windows.append(Entry(id: id, window: window, previous: previous))
        activateSelf()
    }

    /// An editor window has closed. When it was the last one, puts the application it came from
    /// back in front, unless the user has gone elsewhere in the meantime: taking the focus then
    /// would take it from the application the user is working in.
    private func windowClosed(_ id: Int) {
        guard let index = windows.firstIndex(where: { $0.id == id }) else { return }
        let closed = windows.remove(at: index)
        guard windows.isEmpty, isSelfActive(), let previous = closed.previous,
            previous.isRunning()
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
            activateSelf: { NSApp.activate() },
            isSelfActive: { NSApp.isActive },
            openWindow: openWindow)
    }
}
