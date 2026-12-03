import Testing

@testable import SnapFlare

/// The key that switches a selection session between its purposes (F-012). The live key is a
/// global hot key, which a test never takes (Space would be gone for every app while it runs);
/// what is tried here is which combinations it asks the system for, and that is the whole of its
/// logic. Holding the key for a session is for the L4 steps of F-012.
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
