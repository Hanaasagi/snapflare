import AppKit
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

/// What the area that the user chooses is for. The choosing is the same; the overlay of a
/// scrolling capture says what it is for, which an area alone cannot tell (F-101).
enum SelectionPurpose: Equatable, Sendable {
    case screenshot
    case scrollingCapture
}

/// Runs one selection session on the real screen and says how it ended (F-001, F-002). The
/// capture coordinator calls it with what the screen looked like at the start; a test of the
/// coordinator replaces it with one that answers at once.
struct SelectionRunner {
    /// Shows the overlays over `displays` and returns when the user has chosen or given up, or
    /// when something took the screen away.
    var run:
        @MainActor (
            _ mode: SelectionModel.Mode, _ displays: [FrozenDisplay],
            _ candidates: [WindowCandidate], _ purpose: SelectionPurpose
        ) async -> SelectionOutcome
}

extension SelectionRunner {
    /// The real overlays, the real Esc key, the real front app and the system's notifications.
    static var live: SelectionRunner {
        SelectionRunner { mode, displays, candidates, purpose in
            let session = SelectionSession(
                mode: mode, displays: displays, candidates: candidates,
                surface: SelectionOverlayController(
                    mode: mode, displays: displays,
                    hint: purpose == .scrollingCapture
                        ? SelectionText.scrollHint(locale: .current) : nil),
                escape: .live, focus: .live, triggers: .live)
            // Only a region session asks for the front; if the system does not grant it, the
            // session goes on, but the cursor may not be a crosshair, which is worth a line in
            // the log.
            let activation = mode == .region ? Task { @MainActor in await warnIfNotActive() } : nil
            let outcome = await session.run()
            activation?.cancel()
            return outcome
        }
    }

    @MainActor
    private static func warnIfNotActive() async {
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, !NSRunningApplication.current.isActive else { return }
        log.error(
            "the app was not made the one in front for the region overlay: the cursor may not be a crosshair"
        )
    }
}

extension SelectionFocus {
    /// The real front app: the one `NSWorkspace` reports, and this app's own process.
    static var live: SelectionFocus {
        SelectionFocus(
            ownPID: ProcessInfo.processInfo.processIdentifier,
            frontmostPID: { NSWorkspace.shared.frontmostApplication?.processIdentifier },
            activateSelf: { NSApp.activate() },
            activate: { pid in
                // Nothing happens for an app that has quit.
                NSRunningApplication(processIdentifier: pid)?
                    .activate(from: NSRunningApplication.current)
            })
    }
}

extension EscapeKey {
    /// The Esc key as a global hot key, held from `start` to `stop`.
    static var live: EscapeKey {
        let holder = EscapeHolder()
        return EscapeKey(start: { holder.start(handler: $0) }, stop: { holder.stop() })
    }
}

/// The hot key behind `EscapeKey.live`.
@MainActor
private final class EscapeHolder {
    private var hotKey: HotKey?

    func start(handler: @escaping @MainActor () -> Void) -> Bool {
        stop()
        let key = HotKey(handler: handler)
        do {
            // Esc by itself: a global hot key does not need a modifier here, because it is only
            // held for the few seconds of a session.
            try key.register(HotKeyBinding(keyCode: 0x35, modifiers: []))
        } catch {
            log.error("the Esc hot key was refused: \(String(describing: error), privacy: .public)")
            return false
        }
        hotKey = key
        return true
    }

    func stop() {
        hotKey?.unregister()
        hotKey = nil
    }
}
