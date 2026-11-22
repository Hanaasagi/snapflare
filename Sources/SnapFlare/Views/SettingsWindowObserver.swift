import AppKit
import SwiftUI

/// Tells when the window it is in closes. It draws nothing and takes no space.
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
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forgetWindow()
            guard let window else { return }
            // Posted on the main thread; no queue means the block runs right then.
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.onClose() }
            }
        }

        private func forgetWindow() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }
    }
}
