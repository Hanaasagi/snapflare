import AppKit

extension EditorKeyEvent {
    /// The key press of `event`, which must be a key down.
    ///
    /// Of the modifiers only ⌘, ⇧, ⌥ and ⌃ are kept. Caps Lock is not part of a shortcut, and the
    /// function flag that the forward delete key and the arrow keys carry is not a choice of the
    /// user's either.
    init(_ event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers: Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        self.init(
            keyCode: event.keyCode, characters: event.charactersIgnoringModifiers ?? "",
            modifiers: modifiers)
    }
}
