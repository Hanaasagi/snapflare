import AppKit
import SwiftUI

/// Tells when the window it is in closes, and asks that the window come to the Space the user is
/// on (`SettingsWindowSpace`). It draws nothing and takes no space.
///
/// The Settings scene is made by the framework, so the window is only reachable from a view in it.
/// The notification is that of the window itself, so it comes every time the window closes, whether
/// the framework keeps the window for the next time or makes a new one.
struct SettingsWindowObserver: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context: Context) -> ObserverView {
        ObserverView()
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onClose = onClose
    }

    final class ObserverView: NSView {
        var onClose: () -> Void = {}
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forgetWindow()
            guard let window else { return }
            SettingsWindowSpace.apply(to: window)
            // Posted on the main thread; no queue means the block runs right then.
            let center = NotificationCenter.default
            observers = [
                center.addObserver(
                    forName: NSWindow.willCloseNotification, object: window, queue: nil
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.onClose() }
                },
                // The framework keeps the window and may set it up again after this, so the ask is
                // made again each time the window becomes key, for the next time it is shown.
                center.addObserver(
                    forName: NSWindow.didBecomeKeyNotification, object: window, queue: nil
                ) { [weak window] _ in
                    MainActor.assumeIsolated {
                        if let window { SettingsWindowSpace.apply(to: window) }
                    }
                },
            ]
        }

        private func forgetWindow() {
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
            observers = []
        }
    }
}
