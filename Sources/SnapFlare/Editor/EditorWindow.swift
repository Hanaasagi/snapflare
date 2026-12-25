import AppKit

/// The editor window (F-005, ADR-018): a plain window that takes the keyboard shortcuts of the
/// editor itself.
///
/// Neither the menu nor the first responder is relied on. The app is an accessory app, so no menu
/// bar is on screen, and the system menu has no ⌘S, ⌘+, ⌘− or ⌘0. Whatever has the keyboard in the
/// window, the shortcuts get to `commands` first.
///
/// The window is never zoomed to the size of the screen, whoever asks: the green light is grey
/// (`EditorWindowChrome`), and what does not go through it, a double click on the bar or a menu
/// that has Zoom, does nothing either.
final class EditorWindow: NSWindow {
    /// What the shortcuts do, set once the window has a session.
    var commands: (@MainActor () -> EditorCommands)?
    /// The smart mosaic card of this window, for Esc and the lever's arrows before the editor's
    /// own keys.
    var smartCard: (@MainActor () -> AutoMosaic?)?

    override func zoom(_ sender: Any?) {}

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
        guard event.type == .keyDown else { return false }
        let key = EditorKeyEvent(event)
        if let auto = smartCard?() {
            if key.keyCode == 53 {
                if auto.state.isSmartLeverDragging {
                    auto.cancelLeverDrag()
                    return true
                }
                if auto.state.isSmartCardOpen {
                    auto.closeCard()
                    return true
                }
            }
            if auto.isCardOpen, auto.leverFocused,
                case .nudge(let dx, let dy) = EditorKeyMap.action(for: key), dy == 0, dx != 0
            {
                auto.moveLever(by: dx > 0 ? 1 : -1)
                return true
            }
        }
        guard let commands else { return false }
        return commands().handle(key)
    }
}

extension EditorWindow {
    /// The system's numbers of the editor windows that are on screen, and of the layers of their
    /// attributes (M10.4), which are part of the editor on the screen. A capture keeps them where
    /// it leaves out the other windows of the app: the user may want a picture of an editor
    /// (F-005). A minimized window is not on screen, and so not in it.
    static func onScreenWindowIDs() -> Set<CGWindowID> {
        windowIDs(of: NSApplication.shared.windows, isVisible: { $0.isVisible })
    }

    /// The numbers of those of `windows` that are a part of an editor and for which `isVisible`
    /// says that they are on screen.
    static func windowIDs(of windows: [NSWindow], isVisible: (NSWindow) -> Bool) -> Set<CGWindowID>
    {
        Set(
            windows.compactMap { window in
                guard window is EditorWindow || window is AttributeLayerPanel, isVisible(window),
                    window.windowNumber > 0
                else { return nil }
                return CGWindowID(window.windowNumber)
            })
    }
}
