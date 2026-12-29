import AppKit

/// Owns the Settings window (F-009, M11.10 v2; ADR-059 revision 2). The window is created and
/// configured once here — fixed 660 × 420, full-size content with a hidden, transparent title bar
/// and no separator, no minimize or zoom — so the SwiftUI content (a `NavigationSplitView` whose
/// sidebar carries the system Liquid Glass) is shown in a window we control, not the framework's
/// `Settings` scene window whose title bar and toolbar it keeps resetting.
///
/// The page name is drawn in the content; the window title is kept set to it (hidden) for
/// accessibility and the window list. Showing the window and giving the keyboard back afterwards
/// are `SettingsLauncher`'s job, as for the editor; this controller only owns the window.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    /// - Parameters:
    ///   - content: Makes the content view, given a callback that reports the selected page so the
    ///     window title can follow it.
    ///   - onClose: Called when the window closes (the launcher gives the keyboard back).
    init(
        content: (_ pageChanged: @escaping (SettingsPage) -> Void) -> NSView,
        onClose: @escaping () -> Void
    ) {
        self.onClose = onClose
        let size = NSSize(width: SettingsView.width, height: SettingsView.contentHeight)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false)
        // The title is visible but blank: a visible title reserves the toolbar's title region so
        // the language picker (.primaryAction) sits at the top-right. With .hidden the picker packs
        // to the leading edge (measured by the 2026-12-29 sidebar probe, DP vs D). The page name is
        // drawn in the content, so the displayed title stays a space; the page name is kept as the
        // accessibility title (set in the content callback below).
        window.titleVisibility = .visible
        window.title = " "
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isEnabled = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.setContentSize(size)
        window.contentMinSize = size
        window.contentMaxSize = size
        SettingsWindowSpace.apply(to: window)
        super.init(window: window)
        window.delegate = self
        window.contentView = content { [weak self] page in
            self?.window?.setAccessibilityTitle(
                RecentsText.string(page.titleKey, locale: LanguageStore.shared.snapshot.uiLocale))
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SettingsWindowController is made in code") }

    /// Brings the window to the front on the Space the user is on. The launcher activates the app.
    func show() {
        guard let window else { return }
        SettingsWindowSpace.apply(to: window)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}
