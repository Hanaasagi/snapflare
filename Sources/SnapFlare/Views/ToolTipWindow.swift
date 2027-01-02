import AppKit
import SwiftUI

/// What shows and hides the hover tooltip (M12.5). The real one is the shared `ToolTipWindow`; a
/// test passes its own to watch what is asked without making a window.
@MainActor
protocol ToolTipPresenting: AnyObject {
    /// Name the control at `anchor` (its rect on the screen) after the usual beat.
    func show(text: String, anchor: NSRect)
    /// Take the tip down and cancel any wait for one.
    func hide()
}

/// The real presenter: the one self-drawn tooltip window.
@MainActor
final class RealToolTipPresenter: ToolTipPresenting {
    func show(text: String, anchor: NSRect) { ToolTipWindow.show(text: text, anchor: anchor) }
    func hide() { ToolTipWindow.hide() }
}

/// The one hover tooltip (M12.5, ADR-065): a borderless, non-activating panel that floats a little
/// above the selection overlay (which is at the screen saver's level), ignores the mouse, and
/// joins every space. It is self-drawn rather than the system tooltip because the system's does
/// not present over the non-activating panels the bars live in.
///
/// One at a time, and timed as a group: the first hover of a spell waits `firstDelay`, but once a
/// tip has been up, moving to a neighbouring control brings its tip after only `adjacentDelay`.
/// Leaving takes the tip down at once (a short fade) and keeps the group warm for `grace`; after
/// that quiet window the next hover is a first one again. A press anywhere, or the app leaving the
/// front, takes the tip down too. The real look and timing are for L4; the placement is
/// `ToolTipGeometry`'s and the warm/cold wait is `delay(sinceLastActive:)`, tested on their own.
final class ToolTipWindow: NSPanel {
    /// How long the pointer rests before the first tip of a spell comes.
    static let firstDelay: TimeInterval = 0.6
    /// How long before a tip comes when the pointer moves to a neighbouring control while the group
    /// is warm: the next tip follows quickly instead of waiting the full first delay.
    static let adjacentDelay: TimeInterval = 0.1
    /// How long after a tip goes down the group stays warm. Re-entering within this window still
    /// gets the short delay; after it, the next hover is a first one again.
    static let grace: TimeInterval = 0.5
    /// How long the tip fades in.
    static let fadeIn: TimeInterval = 0.12
    /// How long the tip fades out.
    static let fadeOut: TimeInterval = 0.08

    private static var current: ToolTipWindow?
    private static var pending: DispatchWorkItem?
    /// When a tip last went up or came down: the start of the warm window.
    private static var lastActive: Date?
    private static var pressMonitor: Any?
    private static var resignObserver: Any?

    /// Ask for a tip naming the control at `anchor`. The first hover of a spell waits `firstDelay`;
    /// a neighbouring control while the group is warm waits only `adjacentDelay`. Replaces any
    /// pending ask.
    static func show(text: String, anchor: NSRect) {
        cancelPending()
        let interval = lastActive.map { Date().timeIntervalSince($0) }
        let work = DispatchWorkItem { present(text: text, anchor: anchor) }
        pending = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + delay(sinceLastActive: interval), execute: work)
    }

    /// The wait for a tip: short while the group is warm (a tip was up within `grace`), the full
    /// first delay otherwise. Pure, so a test drives it without a window or a clock.
    static func delay(sinceLastActive interval: TimeInterval?) -> TimeInterval {
        if let interval, interval < grace { return adjacentDelay }
        return firstDelay
    }

    /// Take the tip down and cancel any wait for one. A tip that was up fades out and leaves the
    /// group warm for `grace`; a wait that never came to anything is just cancelled.
    static func hide() {
        cancelPending()
        if let tip = current {
            current = nil
            lastActive = Date()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = fadeOut
                tip.animator().alphaValue = 0
            } completionHandler: {
                // The completion runs on the main thread; orderOut is main-actor isolated.
                MainActor.assumeIsolated { tip.orderOut(nil) }
            }
        }
        removeMonitors()
    }

    private static func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    private static func present(text: String, anchor: NSRect) {
        current?.orderOut(nil)
        let tip = ToolTipWindow(text: text)
        current = tip
        lastActive = Date()
        let origin = ToolTipGeometry.origin(
            for: tip.frame.size, anchor: anchor, screen: screenFrame(for: anchor))
        tip.setFrameOrigin(origin)
        tip.alphaValue = 0
        tip.orderFrontRegardless()
        installMonitors()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeIn
            tip.animator().alphaValue = 1
        }
    }

    /// The visible part of the screen the control is on; the main screen when none is found.
    private static func screenFrame(for anchor: NSRect) -> NSRect {
        let center = CGPoint(x: anchor.midX, y: anchor.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
        return screen?.visibleFrame ?? .zero
    }

    /// A press anywhere takes the tip down; the app leaving the front does too, so it does not
    /// linger over another app. Installed while a tip is up, removed when it goes.
    private static func installMonitors() {
        if pressMonitor == nil {
            pressMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { event in
                hide()
                return event
            }
        }
        if resignObserver == nil {
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated { hide() }
            }
        }
    }

    private static func removeMonitors() {
        if let pressMonitor {
            NSEvent.removeMonitor(pressMonitor)
            self.pressMonitor = nil
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
            self.resignObserver = nil
        }
    }

    private let hosting: NSHostingView<ToolTipView>

    private init(text: String) {
        hosting = NSHostingView(rootView: ToolTipView(text: text))
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 4)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        setContentSize(hosting.fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
