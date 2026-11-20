import Carbon.HIToolbox

/// Reads the keyboard shortcuts that macOS itself has claimed, such as Mission Control, Spotlight
/// and the built-in screenshot keys.
///
/// A system shortcut wins over every app's hot key: registering the same combination succeeds,
/// but the press never reaches the app. Shortcuts of other apps cannot be read at all, because
/// macOS has no API for it.
enum SystemShortcuts {
    /// The shortcuts that are switched on right now. Reads the live system settings.
    static func enabled() -> [HotKeyBinding] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
            let entries = unmanaged?.takeRetainedValue() as? [[String: Any]]
        else {
            return []
        }
        return bindings(from: entries)
    }

    /// Converts entries in the shape `CopySymbolicHotKeys` returns. Disabled entries and entries
    /// without a usable key code are skipped.
    static func bindings(from entries: [[String: Any]]) -> [HotKeyBinding] {
        entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                let keyCode = UInt32(exactly: code)
            else {
                return nil
            }
            let mask = entry[kHISymbolicHotKeyModifiers as String] as? Int ?? 0
            return HotKeyBinding(keyCode: keyCode, modifiers: .init(carbonMask: mask))
        }
    }
}
