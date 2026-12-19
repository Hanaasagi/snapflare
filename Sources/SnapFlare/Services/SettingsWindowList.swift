import AppKit
import CoreGraphics

/// The windows of System Settings, read from the window server (F-017). The positions, owners and
/// layers of windows can be read by any app without a permission (only the titles of other apps'
/// windows need Screen Recording, and this never asks for them), so the guide does not add a
/// second permission to the one it is there to get.
struct SettingsWindowList: SettingsWindowSource {
    static let bundleIdentifier = "com.apple.systempreferences"

    /// The window the entry `info` of `CGWindowListCopyWindowInfo` describes and the process it
    /// belongs to, or nil when the entry lacks a field.
    static func parse(_ info: [String: Any]) -> (window: SettingsWindow, ownerPID: Int32)? {
        guard
            let number = (info[kCGWindowNumber as String] as? NSNumber)?.intValue,
            let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
            let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
            let frame = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary)
        else { return nil }
        let window = SettingsWindow(
            number: number, frame: frame,
            layer: (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
            alpha: (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1,
            isOnScreen: (info[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false)
        return (window, pid)
    }

    private func processIdentifiers() -> Set<Int32> {
        Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier)
                .map(\.processIdentifier))
    }

    func isRunning() -> Bool {
        !processIdentifiers().isEmpty
    }

    /// One window by its number: much cheaper than listing every window on the screen. The array
    /// of numbers holds the numbers themselves, not objects, so it is made without callbacks.
    func window(number: Int) -> SettingsWindow? {
        var raw: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: UInt(number))]
        guard let array = CFArrayCreate(kCFAllocatorDefault, &raw, 1, nil),
            let list = CGWindowListCreateDescriptionFromArray(array) as? [[String: Any]],
            let info = list.first, let parsed = Self.parse(info),
            processIdentifiers().contains(parsed.ownerPID),
            parsed.window.isOnScreen, parsed.window.alpha > 0
        else { return nil }
        return parsed.window
    }

    func mainWindow() -> SettingsWindow? {
        let pids = processIdentifiers()
        guard !pids.isEmpty,
            let list = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return nil }
        return SettingsWindow.main(
            in: list.compactMap { info in
                guard let parsed = Self.parse(info), pids.contains(parsed.ownerPID) else {
                    return nil
                }
                return parsed.window
            })
    }

    /// Whether the window `card` is in front of the window `settings`, both by number. Raising
    /// System Settings puts its window over the card, which the guide then puts back.
    static func isWindow(_ card: Int, above settings: Int) -> Bool {
        guard
            let list = CGWindowListCopyWindowInfo(
                [.optionOnScreenAboveWindow], CGWindowID(settings)) as? [[String: Any]]
        else { return false }
        return list.contains { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == card }
    }
}
