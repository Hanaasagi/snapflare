import Testing

@testable import SnapFlare

/// The key that switches a selection session between its purposes (F-012). The live key is a
/// global hot key, which a test never takes (Space would be gone for every app while it runs);
/// what is tried here is which combinations it asks the system for, and what it does with the
/// answers of the system, which are given by a stand-in. That the system really sends the
/// presses is for the L4 steps of F-012.
@Suite("SwitchKey")
struct SwitchKeyTests {
    private let space = SwitchKey.keyCode

    @Test("the switch key is Space")
    func isSpace() {
        #expect(SwitchKey.keyCode == 0x31)
    }

    @Test("a session that no modifier started asks for the plain key only")
    func plainKeyOnly() {
        #expect(SwitchKey.bindings(under: []) == [HotKeyBinding(keyCode: space, modifiers: [])])
    }

    @Test("with the modifiers of the shortcut that started it, it also asks for the key with them")
    func withTheModifiersOfTheTrigger() {
        #expect(
            SwitchKey.bindings(under: [.control, .option]) == [
                HotKeyBinding(keyCode: space, modifiers: []),
                HotKeyBinding(keyCode: space, modifiers: [.control, .option]),
            ])
    }

    @Test(
        "for any trigger it asks for the plain key first and then the key under the trigger's modifiers",
        arguments: [
            HotKeyBinding.Modifiers.control, .option, .shift, .command,
            [.control, .option], [.command, .shift], [.control, .option, .shift, .command],
        ])
    func plainFirstThenTheTrigger(modifiers: HotKeyBinding.Modifiers) {
        let bindings = SwitchKey.bindings(under: modifiers)

        #expect(bindings.count == 2)
        #expect(bindings.first == HotKeyBinding(keyCode: space, modifiers: []))
        #expect(bindings.last == HotKeyBinding(keyCode: space, modifiers: modifiers))
    }

    @Test("it never asks for the same combination twice, which the system would refuse")
    func noCombinationTwice() {
        for modifiers in [HotKeyBinding.Modifiers([]), [.control, .option], .command] {
            let bindings = SwitchKey.bindings(under: modifiers)
            #expect(Set(bindings).count == bindings.count)
        }
    }

    @Test("the modifiers of a switching are the ones the key is asked for with")
    func purposeSwitchingKeepsTheModifiers() {
        let trigger: HotKeyBinding.Modifiers = [.control, .option]
        let switching = PurposeSwitching(modifiers: trigger)

        #expect(SwitchKey.bindings(under: switching.modifiers).last?.modifiers == trigger)
        #expect(switching == PurposeSwitching(modifiers: [.option, .control]))
        #expect(switching != PurposeSwitching(modifiers: [.control]))
    }
}

/// What the live switch key does with what the system says, with the system played by a stand-in
/// that takes every key unless it is told to refuse it.
@MainActor
@Suite("SwitchKey, taking and letting go")
struct SwitchKeyHoldingTests {
    private let plain = HotKeyBinding(keyCode: SwitchKey.keyCode, modifiers: [])
    private let held = HotKeyBinding(keyCode: SwitchKey.keyCode, modifiers: [.control, .option])

    /// The system. It records what was asked for, what is held now, and what was let go.
    @MainActor
    private final class System {
        var refused: Set<HotKeyBinding> = []
        private(set) var asked: [HotKeyBinding] = []
        private(set) var taken: [HotKeyBinding] = []
        private(set) var events: [String] = []
        private var handlers: [HotKeyBinding: @MainActor () -> Void] = [:]

        struct Refusal: Error {}

        func take(
            _ binding: HotKeyBinding, _ handler: @escaping @MainActor () -> Void
        ) throws -> @MainActor () -> Void {
            asked.append(binding)
            if refused.contains(binding) { throw Refusal() }
            taken.append(binding)
            handlers[binding] = handler
            events.append("take")
            return { [self] in
                taken.removeAll { $0 == binding }
                handlers[binding] = nil
                events.append("let go")
            }
        }

        /// The user presses `binding`. Nothing happens for a key that nobody holds.
        func press(_ binding: HotKeyBinding) { handlers[binding]?() }
    }

    private func key(_ system: System, under modifiers: HotKeyBinding.Modifiers) -> SwitchKey {
        SwitchKey.live(under: modifiers, taking: system.take)
    }

    @Test("it takes the plain key and the key with the modifiers, and says it is ready")
    func takesBoth() {
        let system = System()
        let switchKey = key(system, under: [.control, .option])

        #expect(switchKey.start {})
        #expect(system.asked == [plain, held])
        #expect(system.taken == [plain, held])
    }

    @Test("a press of either key reaches the handler")
    func eitherKeyIsHeard() {
        let system = System()
        let switchKey = key(system, under: [.control, .option])
        var presses = 0
        _ = switchKey.start { presses += 1 }

        system.press(plain)
        system.press(held)

        #expect(presses == 2)
    }

    @Test("a session that no modifier started takes the plain key only")
    func plainOnly() {
        let system = System()
        let switchKey = key(system, under: [])

        #expect(switchKey.start {})
        #expect(system.asked == [plain])
    }

    @Test("letting go lets go of every key, and no press is heard after it")
    func letGo() {
        let system = System()
        let switchKey = key(system, under: [.control, .option])
        var presses = 0
        _ = switchKey.start { presses += 1 }

        switchKey.stop()
        system.press(plain)
        system.press(held)

        #expect(system.taken.isEmpty)
        #expect(presses == 0)
    }

    @Test("letting go twice, or without having started, does nothing")
    func letGoWithNothingHeld() {
        let system = System()
        let switchKey = key(system, under: [.control])

        switchKey.stop()
        _ = switchKey.start {}
        switchKey.stop()
        switchKey.stop()

        #expect(system.events == ["take", "take", "let go", "let go"])
    }

    @Test("starting again lets go of the keys of the first time before it takes them again")
    func startingAgain() {
        let system = System()
        let switchKey = key(system, under: [.control, .option])

        _ = switchKey.start {}
        _ = switchKey.start {}

        #expect(
            system.events == ["take", "take", "let go", "let go", "take", "take"])
        #expect(system.taken == [plain, held])
    }

    @Test("the key with the modifiers is a courtesy: refused, the plain key is enough")
    func theCourtesyIsRefused() {
        let system = System()
        system.refused = [held]
        let switchKey = key(system, under: [.control, .option])
        var presses = 0

        #expect(switchKey.start { presses += 1 })
        system.press(plain)

        #expect(system.taken == [plain])
        #expect(presses == 1)
        switchKey.stop()
        #expect(system.taken.isEmpty)
    }

    @Test("without the plain key there is no switching at all, not even with the modifiers")
    func theMainKeyIsRefused() {
        let system = System()
        system.refused = [plain]
        let switchKey = key(system, under: [.control, .option])
        var presses = 0

        #expect(!switchKey.start { presses += 1 })
        system.press(plain)
        system.press(held)

        // Nothing is held, so the user does not get half of a switch: the key with the
        // modifiers is not even asked for.
        #expect(system.asked == [plain])
        #expect(system.taken.isEmpty)
        #expect(presses == 0)
    }

    @Test("a start that fails after one that worked lets go of the keys of the one that worked")
    func failingAfterWorking() {
        let system = System()
        let switchKey = key(system, under: [.control, .option])
        _ = switchKey.start {}

        system.refused = [plain]
        #expect(!switchKey.start {})

        #expect(system.taken.isEmpty)
    }
}
