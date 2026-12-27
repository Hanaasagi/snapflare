import AppKit
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

/// Runs one selection session on the real screen and says how it ended (F-001, F-002, F-012).
/// The capture coordinator calls it with what the screen looked like at the start; a test of the
/// coordinator replaces it with one that answers at once.
struct SelectionRunner {
    /// Shows the overlays over `displays` and returns when the user has chosen or given up, or
    /// when something took the screen away. `purpose` is what the choice is for at the start;
    /// `switching` says how the user may switch it while the overlays are up, and is nil for a
    /// session that cannot be switched. `quickEdit` is present when a selection for a screenshot,
    /// or a window that is picked, is to be edited in place before it is taken (F-014), and nil
    /// when it is the end of the session, as it always was.
    var run:
        @MainActor (
            _ mode: SelectionModel.Mode, _ displays: [FrozenDisplay],
            _ candidates: [WindowCandidate], _ purpose: SelectionPurpose,
            _ switching: PurposeSwitching?, _ quickEdit: QuickEditPlan?
        ) async -> SelectionOutcome
}

extension SelectionRunner {
    /// The real overlays, the real Esc key and switch key, the real front app and the system's
    /// notifications. Preferences are persisted across launches when provided.
    static func live(preferences: AppPreferences? = nil) -> SelectionRunner {
        SelectionRunner { mode, displays, candidates, purpose, switching, quickEdit in
            let session = SelectionSession(
                mode: mode, displays: displays, candidates: candidates,
                // A region session carries the words of a scrolling capture, for it can be
                // switched to one; they are shown only while that is what it is for.
                surface: SelectionOverlayController(
                    mode: mode, displays: displays,
                    hint: mode == .region
                        ? SelectionText.scrollHint(locale: LanguageStore.shared.snapshot.uiLocale)
                        : nil,
                    purpose: purpose, locale: LanguageStore.shared.snapshot.uiLocale),
                escape: .live, focus: .live, triggers: .live, hoverTimer: .live,
                purpose: purpose, switchKey: switching.map { .live(under: $0.modifiers) },
                quickEdit: quickEdit, preferences: preferences,
                magnifierKeys: .live, clipboard: .live)
            // Show a toast (same style as the launch notice) when the user copies a pixel color.
            session.onColorCopied = { colorString in
                Task { @MainActor in
                    let locale = LanguageStore.shared.snapshot.uiLocale
                    let title = String(
                        localized: "magnifier.toast.copied",
                        bundle: .snapflare(matching: locale), locale: locale)
                    let notice = LaunchNoticeController(
                        panel: LaunchNoticePanel(), scheduler: MainScheduler(),
                        text: { title },
                        hint: { colorString },
                        displays: LaunchNoticeController.systemDisplays,
                        mouse: { NSEvent.mouseLocation },
                        reduceMotion: {
                            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                        },
                        announce: LaunchNoticeController.announceToVoiceOver)
                    notice.show()
                    // Sleep keeps `notice` alive for its full display duration.
                    try? await Task.sleep(for: .seconds(LaunchNoticeController.duration + 0.5))
                }
            }
            // Only a region session asks for the front at its start (a window session does when
            // a window is edited); if the system does not grant it, the session goes on, but the
            // cursor may not be a crosshair, which is worth a line in the log.
            let activation = mode == .region ? Task { @MainActor in await warnIfNotActive() } : nil
            let outcome = await session.run()
            activation?.cancel()
            return outcome
        }
    }

    /// Convenience: the live runner with no preferences persistence.
    static var live: SelectionRunner { live() }

    @MainActor
    private static func warnIfNotActive() async {
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let isActive = NSRunningApplication.current.isActive
        // Dev builds only (ADR-011): the crosshair has been missing now and then, and this is
        // how the cursor stood by the time the user could have looked at it.
        #if DEBUG
            let front = isActive ? "in front" : "not in front"
            log.info(
                """
                region session, 300 ms in: the app is \(front, privacy: .public); the system's \
                cursor is \(CursorKeeper.systemCursorKind(), privacy: .public)
                """)
        #endif
        guard !isActive else { return }
        log.error(
            "the app was not made the one in front for the region overlay: the cursor may not be a crosshair"
        )
    }
}

extension QuickEditPlan {
    /// The editor's memory of tools and styles, and the usable part of the screens as the system
    /// says it is now.
    @MainActor
    static func live(memory: EditorStyleMemory = .shared) -> QuickEditPlan {
        QuickEditPlan(
            memory: memory,
            visibleFrame: { id in NSScreen.screens.first { $0.displayID == id }?.visibleFrame })
    }
}

extension SelectionFocus {
    /// The real front app: the one `NSWorkspace` reports, and this app's own process.
    static var live: SelectionFocus {
        SelectionFocus(
            ownPID: ProcessInfo.processInfo.processIdentifier,
            frontmostPID: { NSWorkspace.shared.frontmostApplication?.processIdentifier },
            activateSelf: { SelectionFront.ask() },
            activate: { pid in
                // Nothing happens for an app that has quit.
                NSRunningApplication(processIdentifier: pid)?
                    .activate(from: NSRunningApplication.current)
            })
    }
}

/// Asking the system for the front, for the crosshair of a region session (F-001).
///
/// One ask is not always enough: a request made while a menu is still finishing its tracking is
/// ignored, and the session then runs in the background, where the app may not change the cursor
/// at all. So the ask is made again shortly after if it did not land. Nothing happens when it did,
/// which is the ordinary case of a session started by a shortcut.
@MainActor
enum SelectionFront {
    /// How long to wait before looking whether the app got the front.
    static let wait: Duration = .milliseconds(60)
    /// How many times it asks again. Three, so a session that never gets the front gives up
    /// asking after about a fifth of a second instead of trying for ever.
    static let attempts = 3

    static func ask() {
        NSApp.activate()
        Task { @MainActor in
            for attempt in 1...attempts {
                try? await Task.sleep(for: wait)
                guard !NSRunningApplication.current.isActive else { return }
                #if DEBUG
                    log.info(
                        "the front did not come on ask \(attempt, privacy: .public); asking again")
                #endif
                NSApp.activate()
            }
        }
    }
}

extension EscapeKey {
    /// The Esc key as a global hot key, held from `start` to `stop`.
    static var live: EscapeKey {
        let holder = EscapeHolder()
        return EscapeKey(start: { holder.start(handler: $0) }, stop: { holder.stop() })
    }
}

extension HoverTimer {
    /// The wait as a task that sleeps. A task that is cancelled does not fire, even when it
    /// wakes up in the same moment.
    static var live: HoverTimer {
        let holder = HoverHolder()
        return HoverTimer(
            start: { delay, fire in holder.start(after: delay, fire: fire) },
            cancel: { holder.cancel() })
    }
}

/// The wait behind `HoverTimer.live`.
@MainActor
private final class HoverHolder {
    private var task: Task<Void, Never>?

    func start(after delay: Duration, fire: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            fire()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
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
