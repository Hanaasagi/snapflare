import Carbon.HIToolbox
import Testing

@testable import SnapFlare

@Suite("HotKeyBinding")
struct HotKeyBindingTests {
    @Test("the full-screen shortcut is Control-Option-D")
    func fullScreenDefault() {
        #expect(HotKeyBinding.fullScreen.keyCode == UInt32(kVK_ANSI_D))
        #expect(HotKeyBinding.fullScreen.modifiers == [.control, .option])
        #expect(HotKeyBinding.fullScreen.displayString == "⌃⌥D")
    }

    @Test("the region shortcut is Control-Option-A and the window shortcut is Control-Option-S")
    func regionAndWindowDefaults() {
        #expect(HotKeyBinding.region.keyCode == UInt32(kVK_ANSI_A))
        #expect(HotKeyBinding.region.modifiers == [.control, .option])
        #expect(HotKeyBinding.region.displayString == "⌃⌥A")
        #expect(HotKeyBinding.window.keyCode == UInt32(kVK_ANSI_S))
        #expect(HotKeyBinding.window.modifiers == [.control, .option])
        #expect(HotKeyBinding.window.displayString == "⌃⌥S")
    }

    @Test("the scrolling shortcut is Control-Option-F, and no two defaults are the same")
    func scrollDefault() {
        #expect(HotKeyBinding.scroll.keyCode == UInt32(kVK_ANSI_F))
        #expect(HotKeyBinding.scroll.modifiers == [.control, .option])
        #expect(HotKeyBinding.scroll.displayString == "⌃⌥F")
        let defaults = [HotKeyBinding.region, .window, .fullScreen, .scroll]
        #expect(Set(defaults).count == defaults.count)
    }

    @Test("modifiers are written in the macOS order: control, option, shift, command")
    func modifierOrder() {
        let binding = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_A), modifiers: [.command, .shift, .option, .control])
        #expect(binding.displayString == "⌃⌥⇧⌘A")
    }

    @Test("the modifier symbols alone follow the same order, and no modifier is no symbols")
    func modifierSymbols() {
        #expect(HotKeyBinding.Modifiers([.command, .shift, .option, .control]).symbols == "⌃⌥⇧⌘")
        #expect(HotKeyBinding.Modifiers([.command, .shift]).symbols == "⇧⌘")
        #expect(HotKeyBinding.Modifiers([.option]).symbols == "⌥")
        #expect(HotKeyBinding.Modifiers([]).symbols == "")
    }

    @Test("every ANSI letter key has a name")
    func letterNames() {
        let codes: [Int] = [
            kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
            kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
            kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
            kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
        ]
        let names = codes.map { HotKeyBinding(keyCode: UInt32($0), modifiers: []).displayString }
        #expect(names == "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init))
    }

    @Test("a key without a name falls back to its key code")
    func unknownKey() {
        #expect(HotKeyBinding(keyCode: 200, modifiers: [.command]).displayString == "⌘Key 200")
    }

    @Test("modifiers convert to the Carbon mask")
    func carbonMask() {
        #expect(
            HotKeyBinding.Modifiers([.control, .option]).carbonMask
                == UInt32(controlKey | optionKey))
        #expect(
            HotKeyBinding.Modifiers([.control, .option, .shift, .command]).carbonMask
                == UInt32(controlKey | optionKey | shiftKey | cmdKey))
        #expect(HotKeyBinding.Modifiers([]).carbonMask == 0)
    }

    @Test("a global shortcut needs command, control or option; shift alone is not enough")
    func requiredModifier() {
        let key = UInt32(kVK_ANSI_D)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.command]).hasRequiredModifier)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.control]).hasRequiredModifier)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.option]).hasRequiredModifier)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.shift, .command]).hasRequiredModifier)
        #expect(HotKeyBinding.fullScreen.hasRequiredModifier)
        #expect(!HotKeyBinding(keyCode: key, modifiers: []).hasRequiredModifier)
        #expect(!HotKeyBinding(keyCode: key, modifiers: [.shift]).hasRequiredModifier)
    }

    @Test("the Carbon mask converts back and ignores bits that are not modifiers")
    func fromCarbonMask() {
        #expect(HotKeyBinding.Modifiers(carbonMask: controlKey | optionKey) == [.control, .option])
        // Arrow keys carry an extra function-key flag (0x20000) in system shortcut entries.
        #expect(HotKeyBinding.Modifiers(carbonMask: controlKey | 0x20000) == [.control])
        #expect(HotKeyBinding.Modifiers(carbonMask: 0).isEmpty)
    }
}
