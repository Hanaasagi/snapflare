import AppKit

/// The editor window (F-005, ADR-018): a plain window that takes the keyboard shortcuts of the
/// editor itself.
///
/// Neither the menu nor the first responder is relied on. The app is an accessory app, so no menu
/// bar is on screen, and the system menu has no ⌘S, ⌘+, ⌘− or ⌘0. Whatever has the keyboard in the
/// window, the shortcuts get to `commands` first.
final class EditorWindow: NSWindow {
    /// What the shortcuts do, set once the window has a session.
    var commands: (@MainActor () -> EditorCommands)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    /// Delete, forward delete and Esc are not key equivalents for everyone: a view in the window
    /// may take them first. When none did, they get here.
    override func keyDown(with event: NSEvent) {
        if handle(event) { return }
        super.keyDown(with: event)
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, let commands else { return false }
        return commands().handle(EditorKeyEvent(event))
    }
}

extension EditorWindow {
    /// The system's numbers of the editor windows that are on screen. A capture keeps them where
    /// it leaves out the other windows of the app: the user may want a picture of an editor
    /// (F-005). A minimized window is not on screen, and so not in it.
    static func onScreenWindowIDs() -> Set<CGWindowID> {
        Set(
            NSApplication.shared.windows.compactMap { window in
                guard window is EditorWindow, window.isVisible, window.windowNumber > 0 else {
                    return nil
                }
                return CGWindowID(window.windowNumber)
            })
    }
}
