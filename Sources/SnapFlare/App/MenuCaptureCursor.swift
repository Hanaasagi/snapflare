import AppKit

/// The crosshair and the front for a capture started from the menu bar's menu (F-022).
///
/// The menu sends its action while it is still finishing its tracking, and the system ignores a
/// request for the front made from inside that. The controller runs the action on the next turn
/// of the main loop, when the menu is done; this asks for the front and holds the crosshair then,
/// before the pictures are frozen, so the pointer changes as soon as the menu closes instead of
/// when the overlay appears. The session still holds the crosshair of its own; this one is let go
/// when the capture is over.
///
/// It also keeps the front to give back. The session notes who was in front when it starts, but
/// by then this has already asked for the front, so the session would see this app and have
/// nobody to give it back to. This remembers the app from before the ask, and gives the front
/// back only if this app still has it when the capture is over.
@MainActor
final class MenuCaptureCursor {
    private let keeper: CursorKeeper
    private let hasPermission: @MainActor () -> Bool
    private let front: @MainActor () -> Int32?
    private let own: Int32
    private let askFront: @MainActor () -> Void
    private let restore: @MainActor (Int32) -> Void
    private var previous: Int32?

    /// - Parameters:
    ///   - keeper: What holds the crosshair until the overlay takes over.
    ///   - hasPermission: Whether the screen may be captured. With no permission the capture goes
    ///     to the alert and the guide, and the pointer is left alone.
    ///   - front: Who is in front now.
    ///   - own: This app's process.
    ///   - askFront: Asks for the front, again shortly if it did not land (`SelectionFront`).
    ///   - restore: Gives the front back to an app that still has it.
    init(
        keeper: CursorKeeper = CursorKeeper(),
        hasPermission: @escaping @MainActor () -> Bool = { CGPreflightScreenCaptureAccess() },
        front: @escaping @MainActor () -> Int32? = {
            NSWorkspace.shared.frontmostApplication?.processIdentifier
        },
        own: Int32 = NSRunningApplication.current.processIdentifier,
        askFront: @escaping @MainActor () -> Void = { SelectionFront.ask() },
        restore: @escaping @MainActor (Int32) -> Void = {
            NSRunningApplication(processIdentifier: $0)?.activate()
        }
    ) {
        self.keeper = keeper
        self.hasPermission = hasPermission
        self.front = front
        self.own = own
        self.askFront = askFront
        self.restore = restore
    }

    /// Whether a capture of this kind shows the crosshair of a region session. A full-screen
    /// capture only does when it is edited in place, for then it is a region session that starts
    /// with the whole display selected; a window session never takes the front or the crosshair.
    static func showsCrosshair(for kind: ScreenshotCaptureKind, quickEdit: Bool) -> Bool {
        switch kind {
        case .region, .scroll: true
        case .fullScreen: quickEdit
        case .window: false
        }
    }

    /// Asks for the front and holds the crosshair, before the pictures are frozen. Does nothing
    /// when the screen may not be captured: the alert and the guide have the pointer then.
    func begin() {
        guard hasPermission() else { return }
        previous = front().flatMap { $0 == own ? nil : $0 }
        askFront()
        keeper.hold(.crosshair)
    }

    /// Lets go of the crosshair, and gives the front back if this app still has it. Does nothing
    /// when `begin` did not hold anything.
    func end() {
        keeper.release()
        defer { previous = nil }
        guard let previous, front() == own else { return }
        restore(previous)
    }
}
