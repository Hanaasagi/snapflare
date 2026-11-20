import AppKit

/// A short white flash over one display. A full-screen capture has no overlay, so this is its only
/// sign that something happened.
///
/// The flash belongs to this app, and captures exclude this app's windows, so it never ends up in
/// a screenshot.
@MainActor
enum ScreenFlash {
    /// Flashes the display with `displayID`. Does nothing when that display is gone.
    static func show(on displayID: CGDirectDisplayID) {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) else {
            return
        }

        let window = NSWindow(
            contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        // The animation closure below keeps the window alive; closing must not release it again.
        window.isReleasedWhenClosed = false
        window.backgroundColor = .white
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // Above full-screen apps and on every Space, so the flash is visible wherever the capture
        // was taken.
        window.level = .screenSaver
        window.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        window.alphaValue = 0.7
        window.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 0
        } completionHandler: {
            // AppKit calls this on the main thread.
            MainActor.assumeIsolated { window.close() }
        }
    }
}
