import AppKit
import SwiftUI
import os

/// A view that shows nothing and reads the action that opens the Settings window out of its
/// environment, which is the one place that action can be had. See `SettingsOpener`.
struct SettingsActionHolder: View {
    /// Called each time the view's body is evaluated, with the action.
    let hand: @MainActor (_ action: @escaping @MainActor () -> Void) -> Void

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Reading the environment while the body is evaluated is what gets the action; a body
        // that is evaluated again hands the new one over.
        let _ = handOver()
        Color.clear.frame(width: 1, height: 1)
    }

    private func handOver() {
        let action = openSettings
        hand { action() }
    }
}

/// Opens the Settings window from outside any view of the app. See F-015 and ADR-049.
///
/// The way to open the `Settings` scene of a SwiftUI app is `openSettings`, an action that only
/// a view has, in its environment. The app has no view on screen any more: the icon in the menu
/// bar, whose popover was that view, is gone. So the opener keeps a view that is not on screen:
/// a hosting view that is in no window, 1 × 1 points large, whose root reads the action and hands
/// it over. Measured on macOS 26.6.2 (probe 2026-12-18-m11-1-open-settings, technique A2): the
/// action opens the same window every time, a second one never, in 13 to 49 ms, and 100 ms when
/// the window has to be made.
///
/// It is the only way that was found to be both small and to keep the window as it is. An own
/// window for Settings changes how the window looks and where it sits; the other ways are in
/// ADR-049.
@MainActor
final class SettingsOpener {
    /// What `install` is given: the place to hand the action to.
    typealias Hand = @MainActor (_ action: @escaping @MainActor () -> Void) -> Void

    private let install: @MainActor (_ hand: @escaping Hand) -> AnyObject
    private var keeper: AnyObject?
    private var action: (@MainActor () -> Void)?

    /// - Parameter install: Makes the view that reads the action and returns what has to be kept
    ///   alive for it to go on being there. Tests pass their own; the app's is `hostingView`.
    init(
        install: @escaping @MainActor (_ hand: @escaping Hand) -> AnyObject =
            SettingsOpener.hostingView
    ) {
        self.install = install
    }

    /// Makes the view that holds the action. Does nothing when it is there already.
    func start() {
        guard keeper == nil else { return }
        keeper = install { [weak self] action in self?.action = action }
    }

    /// Opens the Settings window, or brings it forward when it is open.
    ///
    /// When the action never came, which would be a change of the framework, the view is made
    /// again once, and when that does not help, the failure is logged: there is nothing else the
    /// app can do from here, and it must not crash a user who asked to open its settings.
    func open() {
        if action == nil {
            keeper = nil
            start()
        }
        guard let action else {
            log.error("The action that opens the Settings window was not handed over")
            return
        }
        action()
    }

    /// The real thing: a hosting view that is in no window.
    static func hostingView(hand: @escaping Hand) -> AnyObject {
        let host = NSHostingView(rootView: SettingsActionHolder(hand: hand))
        host.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        // The body is evaluated when the view is laid out, which is what hands the action over.
        host.layoutSubtreeIfNeeded()
        return host
    }
}

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "settings")
