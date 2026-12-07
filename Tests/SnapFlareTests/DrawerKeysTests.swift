import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// The keys of the drawer (F-013 "键位"), and the copies of them that the hand which has just
/// pressed the opening key needs.
@Suite("DrawerKeys")
struct DrawerKeysTests {
    private let trigger: HotKeyBinding.Modifiers = [.control, .option]

    private func command(
        _ code: Int, _ modifiers: HotKeyBinding.Modifiers = [], in keys: [DrawerKey]
    ) -> DrawerCommand? {
        keys.first {
            $0.binding == HotKeyBinding(keyCode: UInt32(code), modifiers: modifiers)
        }?.command
    }

    @Test("the key codes are those of the physical keys")
    func keyCodes() {
        #expect(DrawerKeys.returnKey == UInt32(kVK_Return))
        #expect(DrawerKeys.escape == UInt32(kVK_Escape))
        #expect(DrawerKeys.delete == UInt32(kVK_Delete))
        #expect(DrawerKeys.forwardDelete == UInt32(kVK_ForwardDelete))
        #expect(DrawerKeys.home == UInt32(kVK_Home))
        #expect(DrawerKeys.end == UInt32(kVK_End))
        #expect(DrawerKeys.leftArrow == UInt32(kVK_LeftArrow))
        #expect(DrawerKeys.rightArrow == UInt32(kVK_RightArrow))
        #expect(DrawerKeys.letterC == UInt32(kVK_ANSI_C))
        #expect(DrawerKeys.letterE == UInt32(kVK_ANSI_E))
        #expect(DrawerKeys.letterP == UInt32(kVK_ANSI_P))
        #expect(DrawerKeys.space == UInt32(kVK_Space))
    }

    @Test("each key does what the table of F-013 says")
    func commands() {
        let keys = DrawerKeys.table(trigger: trigger)
        let expected: [(Int, HotKeyBinding.Modifiers, DrawerCommand)] = [
            (kVK_LeftArrow, [], .previous), (kVK_RightArrow, [], .next),
            (kVK_LeftArrow, .option, .pageBack), (kVK_RightArrow, .option, .pageForward),
            (kVK_LeftArrow, .command, .first), (kVK_RightArrow, .command, .last),
            (kVK_Home, [], .first), (kVK_End, [], .last),
            (kVK_Return, [], .copy), (kVK_ANSI_C, .command, .copy),
            (kVK_ANSI_E, [], .edit), (kVK_Return, .command, .edit),
            (kVK_ANSI_P, [], .pin), (kVK_Space, [], .peek),
            (kVK_Delete, [], .delete), (kVK_ForwardDelete, [], .delete),
            (kVK_Delete, .command, .delete), (kVK_Escape, [], .close),
        ]
        for (code, modifiers, wanted) in expected {
            #expect(
                command(code, modifiers, in: keys) == wanted,
                "key \(code) with \(modifiers.symbols)")
        }
    }

    @Test("the keys the drawer does not use stay with the application in front")
    func keysLeftAlone() {
        let keys = DrawerKeys.table(trigger: trigger)
        for code in [kVK_UpArrow, kVK_DownArrow, kVK_ANSI_Q, kVK_PageUp, kVK_PageDown] {
            #expect(command(code, in: keys) == nil, "key \(code)")
            #expect(command(code, trigger, in: keys) == nil, "key \(code) with the trigger")
        }
    }

    @Test("only the arrows repeat, with Option too, and so do their copies")
    func repeating() {
        let keys = DrawerKeys.table(trigger: trigger)
        let repeating = Set(keys.filter(\.repeats).map(\.command))
        #expect(repeating == [.previous, .next, .pageBack, .pageForward])
        // Each of those has the key with the trigger as well.
        #expect(keys.filter(\.repeats).count == 6)
        for key in keys where !key.repeats {
            #expect(![.previous, .next, .pageBack, .pageForward].contains(key.command))
        }
    }

    @Test("each key that needs no modifier comes again with the modifiers of the trigger")
    func copiesWithTheTrigger() {
        let keys = DrawerKeys.table(trigger: trigger)
        let plain = keys.filter { $0.binding.modifiers.isEmpty }
        #expect(plain.count == 11)
        for key in plain {
            let copy = keys.first {
                $0.binding == HotKeyBinding(keyCode: key.binding.keyCode, modifiers: trigger)
            }
            #expect(copy?.command == key.command, "key \(key.binding.keyCode)")
            #expect(copy?.repeats == key.repeats, "key \(key.binding.keyCode)")
        }
        #expect(keys.count == 29)
    }

    @Test("the keys that already need a modifier do not come again with the trigger")
    func noCopiesOfModifiedKeys() {
        let keys = DrawerKeys.table(trigger: trigger)
        #expect(command(kVK_ANSI_C, [.command, .control, .option], in: keys) == nil)
        #expect(command(kVK_LeftArrow, [.option, .control], in: keys) == .previous)
    }

    @Test("no combination is in the table twice, whatever modifiers open the drawer")
    func unique() {
        for raw in 0..<16 {
            let modifiers = HotKeyBinding.Modifiers(rawValue: UInt8(raw))
            let bindings = DrawerKeys.table(trigger: modifiers).map(\.binding)
            #expect(Set(bindings).count == bindings.count, "trigger \(modifiers.symbols)")
        }
    }

    @Test("a trigger that is Command leaves the Command keys as they are")
    func commandTrigger() {
        let keys = DrawerKeys.table(trigger: .command)
        // Command and Left is already "first", Command and Return "edit": the copies of the
        // plain "previous" and "copy" would be the same combinations, and they lose.
        #expect(command(kVK_LeftArrow, .command, in: keys) == .first)
        #expect(command(kVK_Return, .command, in: keys) == .edit)
        #expect(command(kVK_Delete, .command, in: keys) == .delete)
        #expect(command(kVK_Escape, .command, in: keys) == .close)
        let bindings = keys.map(\.binding)
        #expect(Set(bindings).count == bindings.count)
    }

    @Test("with no modifier to copy the table is the 18 keys themselves")
    func noTrigger() {
        let keys = DrawerKeys.table(trigger: [])
        #expect(keys.count == 18)
        #expect(keys.filter { $0.binding.modifiers.isEmpty }.count == 11)
    }

    @Test("Space comes again with the modifiers of the trigger, as the other plain keys do")
    func spaceWithTheTrigger() {
        let keys = DrawerKeys.table(trigger: trigger)
        #expect(command(kVK_Space, [], in: keys) == .peek)
        #expect(command(kVK_Space, trigger, in: keys) == .peek)
        // Held down, it does not flicker the preview on and off.
        #expect(keys.filter { $0.command == .peek }.allSatisfy { !$0.repeats })
    }

    @Test("the plain keys come first, then the ones with a modifier, then the copies")
    func order() {
        let keys = DrawerKeys.table(trigger: trigger)
        #expect(keys.first?.binding == HotKeyBinding(keyCode: UInt32(kVK_LeftArrow), modifiers: []))
        #expect(keys.prefix(11).allSatisfy { $0.binding.modifiers.isEmpty })
        #expect(keys[11..<18].allSatisfy { !$0.binding.modifiers.isEmpty })
        #expect(keys[11..<18].allSatisfy { $0.binding.modifiers != trigger })
        #expect(keys[18...].allSatisfy { $0.binding.modifiers == trigger })
    }
}
