import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

/// The three magnifier keys a region session takes while the user is choosing: F (color format),
/// C (copy color), R (aspect ratio). Like `EscapeKey` and `SwitchKey`, they are global hot keys for
/// the session only, and the session is given them so a test can play the system (ADR-030).
struct MagnifierKeyHandlers {
    var format: @MainActor () -> Void
    var copy: @MainActor () -> Void
    var ratio: @MainActor () -> Void
}

struct MagnifierKeys {
    /// Starts listening for all three keys. Returns false when the system refused at least one;
    /// the keys it did accept are still held, and `stop` lets them go.
    var start: @MainActor (_ handlers: MagnifierKeyHandlers) -> Bool
    /// Stops listening. Does nothing when nothing is listening.
    var stop: @MainActor () -> Void
}

extension MagnifierKeys {
    /// Virtual key codes: F, C, R.
    static let formatKeyCode: UInt32 = 0x03
    static let copyKeyCode: UInt32 = 0x08
    static let ratioKeyCode: UInt32 = 0x0F

    /// The real Carbon hot keys. There is no L1 for this one: a test never takes a global key.
    @MainActor
    static var live: MagnifierKeys { live(taking: takeAsHotKey) }

    /// How one key is taken: it returns the way to let it go, or throws when the system refuses.
    typealias Taking =
        @MainActor (
            _ binding: HotKeyBinding, _ handler: @escaping @MainActor () -> Void
        ) throws -> @MainActor () -> Void

    /// The same, with the way a key is taken given.
    @MainActor
    static func live(taking take: @escaping Taking) -> MagnifierKeys {
        let holder = MagnifierKeyHolder(take: take)
        return MagnifierKeys(start: { holder.start(handlers: $0) }, stop: { holder.stop() })
    }

    @MainActor
    private static func takeAsHotKey(
        _ binding: HotKeyBinding, _ handler: @escaping @MainActor () -> Void
    ) throws -> @MainActor () -> Void {
        let key = HotKey(handler: handler)
        try key.register(binding)
        return { key.unregister() }
    }
}

/// The hot keys behind `MagnifierKeys.live`.
@MainActor
private final class MagnifierKeyHolder {
    private let take: MagnifierKeys.Taking
    private var releases: [@MainActor () -> Void] = []

    init(take: @escaping MagnifierKeys.Taking) {
        self.take = take
    }

    func start(handlers: MagnifierKeyHandlers) -> Bool {
        stop()
        let keys: [(keyCode: UInt32, name: String, handler: @MainActor () -> Void)] = [
            (MagnifierKeys.formatKeyCode, "F", handlers.format),
            (MagnifierKeys.copyKeyCode, "C", handlers.copy),
            (MagnifierKeys.ratioKeyCode, "R", handlers.ratio),
        ]
        var allAccepted = true
        for key in keys {
            do {
                releases.append(
                    try take(HotKeyBinding(keyCode: key.keyCode, modifiers: []), key.handler))
            } catch {
                allAccepted = false
                log.error(
                    "magnifier \(key.name, privacy: .public) key refused: \(String(describing: error), privacy: .public)"
                )
            }
        }
        return allAccepted
    }

    func stop() {
        for release in releases { release() }
        releases = []
    }
}
