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
    private weak var splitView: NSSplitView?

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
        let window = SidebarFixedWindow(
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
        // A self-owned NSWindow starts at the screen origin (bottom-left); center it so the
        // settings window opens in the middle of the screen instead of the corner.
        window.center()
        SettingsWindowSpace.apply(to: window)
        super.init(window: window)
        window.delegate = self
        window.contentView = content { [weak self] page in
            self?.window?.setAccessibilityTitle(
                RecentsText.string(page.titleKey, locale: LanguageStore.shared.snapshot.uiLocale))
        }
        DispatchQueue.main.async { [weak self] in self?.lockSidebarDivider() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SettingsWindowController is made in code") }

    /// Brings the window to the front on the Space the user is on. The launcher activates the app.
    func show() {
        guard let window else { return }
        SettingsWindowSpace.apply(to: window)
        // Show the window at once, even before the app is active (a menu action is deferred past
        // the user event, so the app may not be front yet). This only orders it front; what makes
        // it become key and stay front is the retrying activation (AppFront), asked early in the
        // menu path and again by the launcher, which lands the app in front even when the first
        // ask is ignored (F-015 settings bug).
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        lockSidebarDivider()
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }

    /// Fixes the sidebar width by telling the window the divider's hot zone; the window swallows
    /// mouse events there (see `SettingsWindow.sendEvent`). `NavigationSplitView` ignores column
    /// bounds and the visibility lock while dragging, and AppKit forbids changing the managed split
    /// view's delegate or holding its position, so the block is applied at the window we own.
    private func lockSidebarDivider() {
        guard let window = window as? SidebarFixedWindow,
            let split = Self.find(NSSplitView.self, in: window.contentView),
            let divider = Self.findNamed("NSSplitDividerView", in: split)
        else { return }
        window.dividerBand = (divider.frame.minX - 6)...(divider.frame.minX + 12)
    }

    private static func find<T: NSView>(_ kind: T.Type, in view: NSView?) -> T? {
        guard let view else { return nil }
        if let match = view as? T { return match }
        for sub in view.subviews { if let match = find(kind, in: sub) { return match } }
        return nil
    }

    private static func findNamed(_ name: String, in view: NSView?) -> NSView? {
        guard let view else { return nil }
        if String(describing: type(of: view)) == name { return view }
        for sub in view.subviews { if let match = findNamed(name, in: sub) { return match } }
        return nil
    }
}

/// The settings window. It swallows mouse events that land on the sidebar divider's hot zone so
/// the divider cannot be dragged (the glass sidebar stays a fixed width); everything else passes
/// through untouched.
private final class SidebarFixedWindow: NSWindow {
    var dividerBand: ClosedRange<CGFloat>?

    override func sendEvent(_ event: NSEvent) {
        if let band = dividerBand,
            SidebarFixedWindow.dividerEvents.contains(event.type),
            band.contains(event.locationInWindow.x)
        {
            return
        }
        super.sendEvent(event)
    }

    private static let dividerEvents: [NSEvent.EventType] = [
        .leftMouseDown, .leftMouseDragged, .leftMouseUp, .mouseMoved, .cursorUpdate,
    ]
}
