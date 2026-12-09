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

    @Test("the region shortcut is Control-Option-A")
    func regionDefault() {
        #expect(HotKeyBinding.region.keyCode == UInt32(kVK_ANSI_A))
        #expect(HotKeyBinding.region.modifiers == [.control, .option])
        #expect(HotKeyBinding.region.displayString == "⌃⌥A")
    }

    @Test("the drawer of the recent screenshots is Control-Option-R")
    func recentsDefault() {
        #expect(HotKeyBinding.recents.keyCode == UInt32(kVK_ANSI_R))
        #expect(HotKeyBinding.recents.modifiers == [.control, .option])
        #expect(HotKeyBinding.recents.displayString == "⌃⌥R")
    }

    @Test("no two defaults are the same, and the window and scrolling captures have none (F-012)")
    func defaultsAreDistinct() {
        let captures = [HotKeyBinding.region, .fullScreen]
        #expect(ScreenshotCaptureKind.allCases.compactMap(\.defaultBinding) == captures)

        let defaults = captures + [.recents]
        #expect(Set(defaults).count == defaults.count)
        #expect(HotKeyAction.allCases.compactMap(\.defaultBinding) == defaults)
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

    @Test("a shortcut needs command, control or option, unless the key is a function key")
    func acceptableShortcuts() {
        let key = UInt32(kVK_ANSI_D)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.command]).isAcceptable)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.control]).isAcceptable)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.option]).isAcceptable)
        #expect(HotKeyBinding(keyCode: key, modifiers: [.shift, .command]).isAcceptable)
        #expect(HotKeyBinding.fullScreen.isAcceptable)
        // A key that types something needs one of the three; shift alone is part of typing.
        #expect(!HotKeyBinding(keyCode: key, modifiers: []).isAcceptable)
        #expect(!HotKeyBinding(keyCode: key, modifiers: [.shift]).isAcceptable)
    }

    @Test("a function key is a shortcut on its own (F-009, ADR-038)")
    func functionKeysAreShortcuts() {
        for code in HotKeyBinding.functionKeys {
            #expect(HotKeyBinding(keyCode: code, modifiers: []).isAcceptable)
            #expect(HotKeyBinding(keyCode: code, modifiers: [.shift]).isAcceptable)
        }
    }

    @MainActor
    @Test("the function keys are F1 to F20, once each, and read that way in a log")
    func functionKeyCodes() {
        let names = KeyNames(character: { _ in nil }, space: { "Space" })

        #expect(HotKeyBinding.functionKeys.count == 20)
        for (index, code) in HotKeyBinding.functionKeys.enumerated() {
            #expect(names.name(of: code) == "F\(index + 1)")
            #expect(
                HotKeyBinding(keyCode: code, modifiers: []).displayString == "F\(index + 1)")
        }
        // The other keys that type nothing are not function keys, and stay out of the rule.
        for other in [
            kVK_ANSI_A, kVK_Space, kVK_Escape, kVK_Delete, kVK_ForwardDelete, kVK_Tab, kVK_Return,
            kVK_LeftArrow, kVK_Home, kVK_ANSI_KeypadEnter,
        ] {
            #expect(!HotKeyBinding.functionKeys.contains(UInt32(other)))
        }
    }

    @Test("the Carbon mask converts back and ignores bits that are not modifiers")
    func fromCarbonMask() {
        #expect(HotKeyBinding.Modifiers(carbonMask: controlKey | optionKey) == [.control, .option])
        // Arrow keys carry an extra function-key flag (0x20000) in system shortcut entries.
        #expect(HotKeyBinding.Modifiers(carbonMask: controlKey | 0x20000) == [.control])
        #expect(HotKeyBinding.Modifiers(carbonMask: 0).isEmpty)
    }
}
