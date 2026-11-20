import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// These tests only feed `SystemShortcuts` hand-made entries. They never read the real keyboard
/// shortcut settings of the Mac they run on.
@Suite("SystemShortcuts")
struct SystemShortcutsTests {
    private func entry(code: Int, modifiers: Int, enabled: Bool) -> [String: Any] {
        [
            kHISymbolicHotKeyCode as String: code,
            kHISymbolicHotKeyModifiers as String: modifiers,
            kHISymbolicHotKeyEnabled as String: enabled,
        ]
    }

    @Test("an enabled entry becomes a binding that can be compared with ours")
    func enabledEntry() {
        let bindings = SystemShortcuts.bindings(from: [
            entry(code: kVK_ANSI_D, modifiers: controlKey | optionKey, enabled: true)
        ])
        #expect(bindings == [.fullScreen])
    }

    @Test("a disabled entry is skipped")
    func disabledEntry() {
        let bindings = SystemShortcuts.bindings(from: [
            entry(code: kVK_ANSI_D, modifiers: controlKey | optionKey, enabled: false)
        ])
        #expect(bindings.isEmpty)
    }

    @Test("bits that are not modifier keys are dropped, as on arrow keys")
    func functionKeyBit() {
        // Mission Control uses Control-Up Arrow; the entry also carries the function-key flag.
        let bindings = SystemShortcuts.bindings(from: [
            entry(code: kVK_UpArrow, modifiers: controlKey | 0x20000, enabled: true)
        ])
        #expect(bindings == [HotKeyBinding(keyCode: UInt32(kVK_UpArrow), modifiers: [.control])])
    }

    @Test("a different modifier set is a different shortcut")
    func differentModifiers() {
        let bindings = SystemShortcuts.bindings(from: [
            entry(code: kVK_ANSI_D, modifiers: controlKey, enabled: true)
        ])
        #expect(!bindings.contains(.fullScreen))
    }

    @Test("entries that are not shaped like system shortcuts are skipped")
    func malformedEntries() {
        let bindings = SystemShortcuts.bindings(from: [
            [:],
            [kHISymbolicHotKeyCode as String: "D", kHISymbolicHotKeyEnabled as String: true],
            [
                kHISymbolicHotKeyModifiers as String: controlKey,
                kHISymbolicHotKeyEnabled as String: true,
            ],
            entry(code: -1, modifiers: 0, enabled: true),
        ])
        #expect(bindings.isEmpty)
    }
}
