import AppKit

/// Which desktop (Space) the Settings window opens on (F-015).
///
/// A window that is shown again goes back to the Space it was last shown on, and the system takes
/// the user there: opening Settings from another desktop switched the desktop to the one the
/// window was last on, and closing it switched back. So the window asks to come to the Space the
/// user is on, and to be shown beside a full-screen app of someone else, the way the panels of the
/// drawer do. The app has no Dock icon, which is what lets its window be shown on the Space of a
/// full-screen app. Which Space the system really chooses is for L4.
@MainActor
enum SettingsWindowSpace {
    /// Asks that `window` come to the Space the user is on when it is shown, and that it may be
    /// shown on the Space of a full-screen app.
    ///
    /// The framework makes the window, so what it set up stays as it is, except for what cannot be
    /// asked for together with this: AppKit raises an exception when a window asks for more than
    /// one of the Space behaviors or of the full-screen behaviors.
    static func apply(to window: NSWindow) {
        var behavior = window.collectionBehavior
        behavior.subtract([.canJoinAllSpaces, .fullScreenPrimary, .fullScreenNone])
        behavior.formUnion([.moveToActiveSpace, .fullScreenAuxiliary])
        window.collectionBehavior = behavior
    }
}
