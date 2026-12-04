import AppKit

#if DEBUG
    import os

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")
#endif

/// Sets a cursor, and goes on setting it for a moment, because the system takes it back at the
/// start of a region session (F-001, ADR-017).
///
/// A region session shows the overlay under a pointer that is at rest and asks for the front right
/// after, and only the app in front may change the cursor. A probe on macOS 26, with a text
/// editor in front before the session, found this. The crosshair that is set while the first
/// cursor update is handled is back to the arrow within 20 ms. The second cursor update comes 15
/// to 30 ms after the app is in front, and what is set in it is taken back again in about four
/// sessions of five; what is set 40 ms after it stayed, in all of 40 sessions. Nothing says when
/// the taking back is over, and once it is, nothing takes the cursor again. So setting the cursor
/// once did not hold, and setting it with every mouse event did nothing for a pointer at rest.
///
/// The keeper sets the cursor at once, and again every `interval` for `repeats` times, and starts
/// over with each `hold(_:)`. What calls `hold(_:)` is the cursor update, which is how the system
/// says that the cursor may have changed.
@MainActor
final class CursorKeeper {
    /// How often the cursor is set again, in seconds.
    static let interval: TimeInterval = 0.025

    /// How many times it is set again after the last `hold(_:)`: 0.4 s together with `interval`.
    /// The latest the probe saw the cursor taken back was about 70 ms after a cursor update, and
    /// a cursor update that comes late, as one did after 385 ms, starts a hold of its own.
    static let repeats = 16

    /// Starts a timer that calls `tick` every `interval` seconds until `tick` says no, and returns
    /// what stops it earlier.
    typealias Repeater =
        @MainActor (
            _ interval: TimeInterval, _ tick: @escaping @MainActor () -> Bool
        ) -> @MainActor () -> Void

    /// The timer on the main run loop.
    static let live: Repeater = { interval, tick in
        let timer = Timer(timeInterval: interval, repeats: true) { timer in
            // The run loop is the main one, so this is the main thread.
            let goesOn = MainActor.assumeIsolated { tick() }
            if !goesOn { timer.invalidate() }
        }
        // In the common modes, so that it goes on while a button is held.
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }

    private let apply: @MainActor (NSCursor) -> Void
    private let repeater: Repeater
    private var held: NSCursor?
    private var remaining = 0
    /// Stops the timer. Nil when none is going.
    private var stopTimer: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - apply: Sets a cursor. A test replaces it to see what was set, for a real cursor needs
    ///     the screen.
    ///   - repeater: The timer. A test replaces it with one that ticks when the test says so.
    init(
        apply: @escaping @MainActor (NSCursor) -> Void = { $0.set() },
        repeater: @escaping Repeater = CursorKeeper.live
    ) {
        self.apply = apply
        self.repeater = repeater
    }

    /// Sets `cursor` now and goes on setting it, every `interval` for `repeats` times. Another
    /// hold in that time starts the count over, on the same timer.
    func hold(_ cursor: NSCursor) {
        apply(cursor)
        held = cursor
        remaining = Self.repeats
        guard stopTimer == nil else { return }
        // Weak, so that a keeper that goes away ends its timer with the next tick.
        stopTimer = repeater(Self.interval) { [weak self] in self?.tick() ?? false }
    }

    /// Stops setting the cursor, for good until the next hold. Does nothing when none is held.
    func release() {
        stopTimer?()
        stopTimer = nil
        held = nil
        remaining = 0
    }

    /// One tick of the timer. Whether it goes on.
    private func tick() -> Bool {
        guard let held else { return false }
        apply(held)
        remaining -= 1
        guard remaining <= 0 else { return true }
        // The timer ends itself on this answer.
        stopTimer = nil
        self.held = nil
        #if DEBUG
            log.info(
                """
                cursor held for \(Self.interval * Double(Self.repeats), format: .fixed(precision: 1)) s; \
                the system's cursor is now \(Self.systemCursorKind(), privacy: .public)
                """)
        #endif
        return false
    }
}

#if DEBUG
    extension CursorKeeper {
        /// What the system's cursor is just now, as far as the cursors this app sets go. For the
        /// log of a developer build only (ADR-011): `NSCursor.currentSystem` is announced to be
        /// deprecated, and it is not what the app should depend on.
        static func systemCursorKind() -> String {
            guard let system = NSCursor.currentSystem else { return "not reported" }
            func isSystem(_ cursor: NSCursor) -> Bool {
                cursor.hotSpot == system.hotSpot && cursor.image.size == system.image.size
            }
            if isSystem(.crosshair) { return "the crosshair" }
            if isSystem(.arrow) { return "the arrow" }
            return "another one (hot spot \(system.hotSpot), \(system.image.size))"
        }
    }
#endif
