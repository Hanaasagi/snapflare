import AppKit
import Carbon.HIToolbox

/// What a key press means to the shortcut recorder (F-009). The rules are plain values, so the
/// recorder control only has to act on the result.
enum RecorderInput: Equatable {
    /// Esc with no modifier: stop recording and leave the shortcut as it was.
    case cancel
    /// Delete with no modifier: remove the shortcut.
    case clear
    /// A key that is no shortcut on its own: no command, control or option, and not a function
    /// key. Not a shortcut yet, keep recording.
    case notAShortcut
    /// A usable shortcut.
    case accept(HotKeyBinding)

    /// What pressing the key with these modifiers means. Esc and Delete are commands only when
    /// pressed alone; with a modifier they are ordinary keys.
    init(keyCode: UInt32, modifiers: HotKeyBinding.Modifiers) {
        if modifiers.isEmpty && keyCode == UInt32(kVK_Escape) {
            self = .cancel
        } else if modifiers.isEmpty && keyCode == UInt32(kVK_Delete) {
            self = .clear
        } else {
            let binding = HotKeyBinding(keyCode: keyCode, modifiers: modifiers)
            self = binding.isAcceptable ? .accept(binding) : .notAShortcut
        }
    }

    /// What an event means. Nil when it means nothing to the recorder: a modifier key pressed
    /// alone, which keeps the recorder waiting, or a key being released.
    init?(event: NSEvent) {
        guard event.type == .keyDown else { return nil }
        self.init(
            keyCode: UInt32(event.keyCode), modifiers: HotKeyBinding.Modifiers(event.modifierFlags))
    }
}

extension HotKeyBinding.Modifiers {
    /// The four modifier keys among the flags. Caps lock, function and keypad flags come with
    /// some keys and are not part of a shortcut.
    init(_ flags: NSEvent.ModifierFlags) {
        var modifiers: Self = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        self = modifiers
    }
}
