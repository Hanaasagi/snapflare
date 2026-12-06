import AppKit
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "drawer")

/// What registers hot keys with the system for the drawer's session, and tells when one goes down
/// and up. A protocol, so that a test can stand in for the system.
@MainActor
protocol SessionKeyBackend: AnyObject {
    /// Called for each press (`true`) and release (`false`) of a key registered here, with the id
    /// it was registered under.
    var onEvent: (@MainActor (_ id: UInt32, _ pressed: Bool) -> Void)? { get set }

    /// Registers `binding` under `id`. False when the system refuses it, which it does when
    /// another app, or this one, already holds the combination.
    func register(_ binding: HotKeyBinding, id: UInt32) -> Bool

    /// Releases the key registered under `id`. Does nothing for one that is not registered.
    func unregister(id: UInt32)
}

/// The keys of the drawer (F-013 "键位", TD-5): taken from every app for as long as the drawer is
/// open, so that the app in front keeps the keyboard focus while the drawer is used.
///
/// A hot key that is registered delivers one press and one release, nothing in between, so a key
/// that is held repeats here, at the rate and after the delay the user set in the system. Only
/// the last key to go down repeats, as it does in a text field.
@MainActor
final class SessionHotKeys {
    /// The seconds before a held key repeats, and between two repeats.
    typealias RepeatTiming = () -> (delay: TimeInterval, interval: TimeInterval)

    /// Ids of the session's keys start here, far above the small numbers `HotKey` counts up from,
    /// so that the handler of one never takes the press meant for the other.
    static let firstID: UInt32 = 0x4000_0000

    private let backend: any SessionKeyBackend
    private let scheduler: any Scheduler
    private let repeatTiming: RepeatTiming
    private let handler: @MainActor (DrawerCommand) -> Void
    private var keys: [UInt32: DrawerKey] = [:]
    private var repeating: (id: UInt32, work: ScheduledWork)?

    /// Whether the keys are registered.
    private(set) var isActive = false

    /// - Parameters:
    ///   - repeatTiming: The user's key repeat settings, asked each time a key is held.
    ///   - handler: Called with the command of each key that goes down, and again for each repeat.
    init(
        backend: any SessionKeyBackend, scheduler: any Scheduler,
        repeatTiming: @escaping RepeatTiming = {
            (delay: NSEvent.keyRepeatDelay, interval: NSEvent.keyRepeatInterval)
        },
        handler: @escaping @MainActor (DrawerCommand) -> Void
    ) {
        self.backend = backend
        self.scheduler = scheduler
        self.repeatTiming = repeatTiming
        self.handler = handler
    }

    /// Registers the drawer's keys. The ones the system refuses are left out: the rest work.
    ///
    /// - Parameter trigger: The modifiers of the chord that opened the drawer, which the hand may
    ///   still be holding for the first key it presses.
    /// - Returns: The bindings that were refused.
    @discardableResult
    func begin(trigger: HotKeyBinding.Modifiers) -> [HotKeyBinding] {
        end()
        var refused: [HotKeyBinding] = []
        for (index, key) in DrawerKeys.table(trigger: trigger).enumerated() {
            let id = Self.firstID + UInt32(index)
            if backend.register(key.binding, id: id) {
                keys[id] = key
            } else {
                refused.append(key.binding)
            }
        }
        backend.onEvent = { [weak self] id, pressed in self?.handle(id, pressed: pressed) }
        isActive = true
        if !refused.isEmpty {
            log.error("drawer keys refused by the system: \(refused.count, privacy: .public)")
        }
        #if DEBUG
            log.info(
                "drawer keys registered: \(self.keys.count, privacy: .public), refused: \(refused.count, privacy: .public)"
            )
        #endif
        return refused
    }

    /// Releases every key. Does nothing when none is registered.
    func end() {
        guard isActive else { return }
        stopRepeating()
        for id in keys.keys { backend.unregister(id: id) }
        keys = [:]
        backend.onEvent = nil
        isActive = false
    }

    private func handle(_ id: UInt32, pressed: Bool) {
        guard let key = keys[id] else { return }
        guard pressed else {
            if repeating?.id == id { stopRepeating() }
            return
        }
        stopRepeating()
        handler(key.command)
        // The command can have ended the session, as Esc does.
        guard isActive, key.repeats else { return }
        let timing = repeatTiming()
        let command = key.command
        repeating = (
            id,
            scheduler.schedule(after: timing.delay, every: timing.interval) { [weak self] in
                guard let self, self.isActive else { return }
                self.handler(command)
            }
        )
    }

    private func stopRepeating() {
        repeating?.work.cancel()
        repeating = nil
    }
}
