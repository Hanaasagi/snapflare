import AppKit
import SwiftUI

/// Pins the Settings window to its fixed size and tells when it closes (F-009, M11.10 v2). It draws
/// nothing and takes no space.
///
/// The window is the framework's `Settings` scene, so it is only reachable from a view in it. The
/// redesign uses a `NavigationSplitView` whose toolbar would otherwise size the window to its
/// content; this pins it to 660 × 420 with a unified toolbar (the page name is the native toolbar
/// title), full-size content so the sidebar glass reaches under the window buttons, and no minimize
/// or zoom. It also asks that the window come to the Space the user is on (`SettingsWindowSpace`).
struct SettingsWindowObserver: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context: Context) -> ObserverView {
        ObserverView()
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onClose = onClose
        view.configureWindow()
    }

    final class ObserverView: NSView {
        var onClose: () -> Void = {}
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forgetWindow()
            guard let window else { return }
            configureWindow()
            let center = NotificationCenter.default
            observers = [
                center.addObserver(
                    forName: NSWindow.willCloseNotification, object: window, queue: nil
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.onClose() }
                },
                // The framework keeps the window and may set it up again after this, so the look is
                // applied again each time the window becomes key.
                center.addObserver(
                    forName: NSWindow.didBecomeKeyNotification, object: window, queue: nil
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.configureWindow() }
                },
            ]
        }

        /// Fixed 660 × 420, unified toolbar, full-size content, no minimize or zoom, active Space.
        func configureWindow() {
            guard let window else { return }
            window.styleMask.insert(.fullSizeContentView)
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
            window.standardWindowButton(.miniaturizeButton)?.isEnabled = false
            window.standardWindowButton(.zoomButton)?.isEnabled = false
            let size = NSSize(width: SettingsView.width, height: SettingsView.contentHeight)
            window.setContentSize(size)
            window.contentMinSize = size
            window.contentMaxSize = size
            SettingsWindowSpace.apply(to: window)
        }

        private func forgetWindow() {
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
            observers = []
        }
    }
}
