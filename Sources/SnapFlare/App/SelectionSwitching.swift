import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

/// How a selection session may be switched between its purposes while it is on the screen
/// (F-012). A session that cannot be switched is given none.
struct PurposeSwitching: Equatable, Sendable {
    /// The modifier keys of the shortcut that started the session. The user may still hold them
    /// when the switch key is pressed, so the key is also taken with them.
    var modifiers: HotKeyBinding.Modifiers
}

/// The key that switches a session between a screenshot and a scrolling capture, for as long as
/// the session lasts. Like Esc (`EscapeKey`) it is a global hot key: the overlay is up, so the
/// user means the key for it, and no other app gets it while it is (ADR-017, ADR-030).
struct SwitchKey {
    /// Starts listening and calls `handler` for each press. Returns false when the system did not
    /// accept the key by itself, which leaves the session without a way to switch: nothing is
    /// held then, not even a key that was taken with the modifiers.
    var start: @MainActor (_ handler: @escaping @MainActor () -> Void) -> Bool
    /// Stops listening. Does nothing when nothing is listening.
    var stop: @MainActor () -> Void
}

extension SwitchKey {
    /// The virtual key code of Space (`kVK_Space`).
    static let keyCode: UInt32 = 0x31

    /// What to ask the system for when a session was started by a shortcut with `modifiers`: the
    /// key by itself, and the key with those modifiers, for a user whose fingers have not let go
    /// of them yet. A hot key is matched with exactly the modifiers it was registered with, so
    /// the one does not stand in for the other. The plain key comes first: it is the one that
    /// has to be taken.
    static func bindings(under modifiers: HotKeyBinding.Modifiers) -> [HotKeyBinding] {
        var bindings = [HotKeyBinding(keyCode: keyCode, modifiers: [])]
        if !modifiers.isEmpty {
            bindings.append(HotKeyBinding(keyCode: keyCode, modifiers: modifiers))
        }
        return bindings
    }

    /// How one key is taken as a global hot key: it says how to let the key go, or throws when
    /// the system does not accept it. `live` is given one, so that a test can play the system.
    typealias Taking =
        @MainActor (
            _ binding: HotKeyBinding, _ handler: @escaping @MainActor () -> Void
        ) throws -> @MainActor () -> Void

    /// The switch key as global hot keys, held from `start` to `stop`, for a session that a
    /// shortcut with `modifiers` started.
    @MainActor
    static func live(under modifiers: HotKeyBinding.Modifiers) -> SwitchKey {
        live(under: modifiers, taking: takeAsHotKey)
    }

    /// The same, with the way a key is taken given.
    @MainActor
    static func live(
        under modifiers: HotKeyBinding.Modifiers, taking take: @escaping Taking
    ) -> SwitchKey {
        let holder = SwitchHolder(modifiers: modifiers, take: take)
        return SwitchKey(start: { holder.start(handler: $0) }, stop: { holder.stop() })
    }

    /// The real way to take a key: Carbon's `RegisterEventHotKey`, through `HotKey`. There is no
    /// L1 for it, since the key would be gone for every app while the test runs.
    @MainActor
    private static func takeAsHotKey(
        _ binding: HotKeyBinding, _ handler: @escaping @MainActor () -> Void
    ) throws -> @MainActor () -> Void {
        let key = HotKey(handler: handler)
        try key.register(binding)
        return { key.unregister() }
    }
}

/// The hot keys behind `SwitchKey.live`.
@MainActor
private final class SwitchHolder {
    private let modifiers: HotKeyBinding.Modifiers
    private let take: SwitchKey.Taking
    private var releases: [@MainActor () -> Void] = []

    init(modifiers: HotKeyBinding.Modifiers, take: @escaping SwitchKey.Taking) {
        self.modifiers = modifiers
        self.take = take
    }

    func start(handler: @escaping @MainActor () -> Void) -> Bool {
        stop()
        for binding in SwitchKey.bindings(under: modifiers) {
            do {
                releases.append(try take(binding, handler))
            } catch {
                if binding.modifiers.isEmpty {
                    // Without the plain key the session cannot be switched, and the key with the
                    // modifiers is not kept alone: it would switch for a user who still holds
                    // them and for nobody else. The plain key is asked for first, so nothing is
                    // held yet.
                    log.error(
                        "the switch key was refused: \(String(describing: error), privacy: .public)"
                    )
                    return false
                }
                // The key with the modifiers is a courtesy. The plain key is enough.
                log.error(
                    "the switch key with the modifiers was refused: \(String(describing: error), privacy: .public)"
                )
            }
        }
        return true
    }

    func stop() {
        for release in releases { release() }
        releases = []
    }
}
