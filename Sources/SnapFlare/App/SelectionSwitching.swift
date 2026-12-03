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
    /// accept the key by itself, which leaves the session without a way to switch.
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

    /// The switch key as global hot keys, held from `start` to `stop`, for a session that a
    /// shortcut with `modifiers` started.
    @MainActor
    static func live(under modifiers: HotKeyBinding.Modifiers) -> SwitchKey {
        let holder = SwitchHolder(modifiers: modifiers)
        return SwitchKey(start: { holder.start(handler: $0) }, stop: { holder.stop() })
    }
}

/// The hot keys behind `SwitchKey.live`.
@MainActor
private final class SwitchHolder {
    private let modifiers: HotKeyBinding.Modifiers
    private var hotKeys: [HotKey] = []

    init(modifiers: HotKeyBinding.Modifiers) {
        self.modifiers = modifiers
    }

    func start(handler: @escaping @MainActor () -> Void) -> Bool {
        stop()
        var plainIsTaken = false
        for binding in SwitchKey.bindings(under: modifiers) {
            let key = HotKey(handler: handler)
            do {
                try key.register(binding)
            } catch {
                // The key with the modifiers is a courtesy. Only the plain key is needed.
                log.error(
                    "the switch key was refused: \(String(describing: error), privacy: .public)")
                continue
            }
            hotKeys.append(key)
            if binding.modifiers.isEmpty { plainIsTaken = true }
        }
        return plainIsTaken
    }

    func stop() {
        for key in hotKeys { key.unregister() }
        hotKeys = []
    }
}
