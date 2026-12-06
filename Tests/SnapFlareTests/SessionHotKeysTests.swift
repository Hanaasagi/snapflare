import Foundation
import Testing

@testable import SnapFlare

/// What takes the place of the system's hot keys in a test: it remembers what was registered and
/// lets the test press and release the keys.
@MainActor
final class FakeSessionKeys: SessionKeyBackend {
    var onEvent: (@MainActor (UInt32, Bool) -> Void)?

    /// The keys that are registered now, by id.
    private(set) var registered: [UInt32: HotKeyBinding] = [:]
    /// The ids that were released, in order.
    private(set) var released: [UInt32] = []
    /// The combinations that the system refuses, as when another app holds them.
    var refused: Set<HotKeyBinding> = []

    func register(_ binding: HotKeyBinding, id: UInt32) -> Bool {
        guard !refused.contains(binding) else { return false }
        registered[id] = binding
        return true
    }

    func unregister(id: UInt32) {
        guard registered.removeValue(forKey: id) != nil else { return }
        released.append(id)
    }

    /// The id that `binding` is registered under.
    func id(of binding: HotKeyBinding) -> UInt32? {
        registered.first { $0.value == binding }?.key
    }

    /// The user presses the key, which only has an effect when it is registered.
    func press(_ binding: HotKeyBinding) {
        guard let id = id(of: binding) else { return }
        onEvent?(id, true)
    }

    /// The user lets go of the key.
    func release(_ binding: HotKeyBinding) {
        guard let id = id(of: binding) else { return }
        onEvent?(id, false)
    }
}

/// The keys of the drawer while it is open: registered with the session, repeated while held.
@MainActor
@Suite("SessionHotKeys")
struct SessionHotKeysTests {
    private let control: HotKeyBinding.Modifiers = [.control, .option]
    private let left = HotKeyBinding(keyCode: DrawerKeys.leftArrow, modifiers: [])
    private let right = HotKeyBinding(keyCode: DrawerKeys.rightArrow, modifiers: [])
    private let returnKey = HotKeyBinding(keyCode: DrawerKeys.returnKey, modifiers: [])
    private let escape = HotKeyBinding(keyCode: DrawerKeys.escape, modifiers: [])

    private final class Rig {
        let backend = FakeSessionKeys()
        let scheduler = ManualScheduler()
        var commands: [DrawerCommand] = []
        var timing = (delay: 0.4, interval: 0.05)
        var keys: SessionHotKeys!

        @MainActor
        init(onCommand: @escaping @MainActor (Rig, DrawerCommand) -> Void = { _, _ in }) {
            keys = SessionHotKeys(
                backend: backend, scheduler: scheduler, repeatTiming: { [unowned self] in timing },
                handler: { [unowned self] command in
                    commands.append(command)
                    onCommand(self, command)
                })
        }
    }

    @Test("beginning registers every key of the table, under ids far above those of HotKey")
    func beginRegistersTheTable() {
        let rig = Rig()
        let refused = rig.keys.begin(trigger: control)

        let table = DrawerKeys.table(trigger: control)
        #expect(refused.isEmpty)
        #expect(rig.keys.isActive)
        #expect(rig.backend.registered.count == table.count)
        #expect(
            rig.backend.registered.keys.sorted()
                == (0..<UInt32(table.count)).map { SessionHotKeys.firstID + $0 })
        #expect(
            Set(rig.backend.registered.values) == Set(table.map(\.binding)))
        #expect(SessionHotKeys.firstID > 0x1000_0000)
    }

    @Test("ending releases every key and stops listening")
    func endReleasesEverything() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        let count = rig.backend.registered.count

        rig.keys.end()

        #expect(rig.backend.registered.isEmpty)
        #expect(rig.backend.released.count == count)
        #expect(!rig.keys.isActive)
        #expect(rig.backend.onEvent == nil)
    }

    @Test("ending a session that has not begun does nothing, and ending twice is harmless")
    func endWithoutBegin() {
        let rig = Rig()
        rig.keys.end()
        #expect(rig.backend.released.isEmpty)

        rig.keys.begin(trigger: control)
        rig.keys.end()
        rig.keys.end()
        #expect(rig.backend.released.count == DrawerKeys.table(trigger: control).count)
    }

    @Test("beginning again releases the old keys first, and registers those of the new trigger")
    func beginAgain() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        rig.keys.begin(trigger: [])

        #expect(rig.backend.registered.count == DrawerKeys.table(trigger: []).count)
        #expect(
            Set(rig.backend.registered.values) == Set(DrawerKeys.table(trigger: []).map(\.binding)))
        #expect(rig.keys.isActive)
    }

    @Test(
        "a key that goes down runs its command",
        arguments: DrawerKeys.table(trigger: [.control, .option]))
    func pressRunsTheCommand(key: DrawerKey) {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(key.binding)

        #expect(rig.commands == [key.command])
    }

    @Test("a key that the system refuses is left out, and the others work")
    func refusedKeyIsLeftOut() {
        let rig = Rig()
        let copy = HotKeyBinding(keyCode: DrawerKeys.letterC, modifiers: [.command])
        rig.backend.refused = [copy]

        let refused = rig.keys.begin(trigger: control)

        #expect(refused == [copy])
        #expect(rig.backend.registered.count == DrawerKeys.table(trigger: control).count - 1)
        rig.backend.press(copy)
        rig.backend.press(right)
        #expect(rig.commands == [.next])
    }

    @Test("letting go of a key runs nothing")
    func releaseRunsNothing() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(returnKey)
        rig.backend.release(returnKey)

        #expect(rig.commands == [.copy])
    }

    @Test("a key that is held repeats after the user's delay, at the user's rate")
    func heldKeyRepeats() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(right)
        #expect(rig.commands == [.next])

        rig.scheduler.advance(by: 0.39)
        #expect(rig.commands == [.next])
        rig.scheduler.advance(by: 0.02)
        #expect(rig.commands == [.next, .next])
        rig.scheduler.advance(by: 0.05)
        #expect(rig.commands.count == 3)
        rig.scheduler.advance(by: 0.15)
        #expect(rig.commands.count == 6)
    }

    @Test("letting go of the key ends the repeat")
    func releaseEndsTheRepeat() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        rig.backend.press(left)
        rig.scheduler.advance(by: 0.5)
        let before = rig.commands.count

        rig.backend.release(left)
        rig.scheduler.advance(by: 1)

        #expect(rig.commands.count == before)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("keys that do something once do not repeat while held")
    func onlyArrowsRepeat() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(returnKey)
        rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.delete, modifiers: []))
        rig.scheduler.advance(by: 2)

        #expect(rig.commands == [.copy, .delete])
        #expect(rig.scheduler.pending == 0)
    }

    @Test("only the key that went down last repeats, and letting go of another does not stop it")
    func lastKeyRepeats() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        rig.backend.press(left)
        rig.backend.press(right)
        #expect(rig.scheduler.pending == 1)

        rig.backend.release(left)
        rig.scheduler.advance(by: 0.41)
        #expect(rig.commands == [.previous, .next, .next])

        rig.backend.release(right)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("a key that goes down again starts its delay over")
    func pressingAgainRestartsTheDelay() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        rig.backend.press(right)
        rig.scheduler.advance(by: 0.3)

        rig.backend.release(right)
        rig.backend.press(right)
        rig.scheduler.advance(by: 0.3)
        #expect(rig.commands == [.next, .next])

        rig.scheduler.advance(by: 0.12)
        #expect(rig.commands == [.next, .next, .next])
    }

    @Test("ending the session stops the repeat")
    func endStopsTheRepeat() {
        let rig = Rig()
        rig.keys.begin(trigger: control)
        rig.backend.press(right)
        rig.scheduler.advance(by: 0.5)
        let before = rig.commands.count

        rig.keys.end()
        rig.scheduler.advance(by: 1)

        #expect(rig.commands.count == before)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("a command that ends the session leaves nothing to repeat")
    func commandThatEnds() {
        let rig = Rig { rig, _ in rig.keys.end() }
        rig.keys.begin(trigger: control)

        rig.backend.press(right)

        #expect(rig.commands == [.next])
        #expect(!rig.keys.isActive)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("a press of an id that is not a session key is ignored")
    func unknownIDIsIgnored() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.onEvent?(7, true)
        rig.backend.onEvent?(SessionHotKeys.firstID + 1000, true)

        #expect(rig.commands.isEmpty)
    }

    @Test("the repeat settings are read again each time a key is held")
    func readsTheSettingsEachTime() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(right)
        #expect(rig.scheduler.dueTimes == [0.4])
        rig.backend.release(right)

        rig.timing = (delay: 0.15, interval: 0.02)
        rig.backend.press(right)
        #expect(rig.scheduler.dueTimes == [0.15])
    }

    @Test("Esc runs the close command")
    func escapeCloses() {
        let rig = Rig()
        rig.keys.begin(trigger: control)

        rig.backend.press(escape)

        #expect(rig.commands == [.close])
    }
}
