import Foundation
import os

/// What the user chose in Settings and keeps between launches (F-009).
///
/// The values are read from `UserDefaults` once, when this is created. After that the values held
/// here are the truth: a change is written to the defaults as well, but a change made to the
/// defaults from outside is not picked up before the next launch. They may be read from any
/// thread, because a screenshot asks for its folder on a background one: the values sit behind a
/// lock, and `UserDefaults` itself is documented as safe to use from any thread, which is why the
/// compiler is told to trust this type.
final class AppPreferences: @unchecked Sendable {
    static let captureShortcutKey = "captureShortcut"
    static let screenshotFolderKey = "screenshotFolder"

    /// What is stored for a shortcut the user removed. Not the same as nothing stored, which
    /// means the default shortcut.
    private static let unsetShortcut = "unset"

    /// Virtual key codes of keys fit in seven bits; anything above is not a key.
    private static let largestKeyCode: UInt32 = 127

    private struct Values: Sendable {
        var captureShortcut: HotKeyBinding?
        var screenshotFolder: String?
    }

    private let defaults: UserDefaults
    private let values: OSAllocatedUnfairLock<Values>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = OSAllocatedUnfairLock(
            initialState: Values(
                captureShortcut: Self.shortcut(in: defaults),
                screenshotFolder: Self.folder(in: defaults)))
    }

    /// The shortcut for a full-screen capture; nil when the user removed it.
    var captureShortcut: HotKeyBinding? {
        values.withLock { $0.captureShortcut }
    }

    func setCaptureShortcut(_ binding: HotKeyBinding?) {
        values.withLock { $0.captureShortcut = binding }
        defaults.set(Self.stored(binding), forKey: Self.captureShortcutKey)
    }

    /// The folder the user chose for screenshot files; nil means following the system.
    var screenshotFolder: String? {
        values.withLock { $0.screenshotFolder }
    }

    func setScreenshotFolder(_ path: String?) {
        values.withLock { $0.screenshotFolder = path }
        if let path {
            defaults.set(path, forKey: Self.screenshotFolderKey)
        } else {
            defaults.removeObject(forKey: Self.screenshotFolderKey)
        }
    }

    // MARK: - Stored form

    /// "unset" for no shortcut, otherwise "<key code>:<Carbon modifier mask>".
    static func stored(_ binding: HotKeyBinding?) -> String {
        guard let binding else { return unsetShortcut }
        return "\(binding.keyCode):\(binding.modifiers.carbonMask)"
    }

    /// Nothing stored, or something that cannot be used as a global shortcut, means the default.
    private static func shortcut(in defaults: UserDefaults) -> HotKeyBinding? {
        guard let text = defaults.object(forKey: captureShortcutKey) as? String else {
            return .fullScreen
        }
        if text == unsetShortcut { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let keyCode = UInt32(parts[0]), keyCode <= largestKeyCode,
            let mask = Int(parts[1])
        else { return .fullScreen }
        let binding = HotKeyBinding(keyCode: keyCode, modifiers: .init(carbonMask: mask))
        return binding.hasRequiredModifier ? binding : .fullScreen
    }

    private static func folder(in defaults: UserDefaults) -> String? {
        guard let path = defaults.object(forKey: screenshotFolderKey) as? String, !path.isEmpty
        else { return nil }
        return path
    }
}
