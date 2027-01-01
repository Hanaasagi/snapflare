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
    static let screenshotFolderKey = "screenshotFolder"
    static let recentRetentionDaysKey = "recentRetentionDays"
    static let quickEditAfterSelectionKey = "quickEditAfterSelection"
    static let copyScreenshotToClipboardKey = "copyScreenshotToClipboard"
    static let permissionGuideShownKey = "permissionGuideShown"
    static let magnifierColorFormatKey = "magnifier.colorFormat"
    static let menuBarIconVisibleKey = "menuBarIconVisible"
    static let uiLanguageKey = "uiLanguage"

    /// The key a shortcut is stored under: one for each action, so that a change to one never
    /// touches another.
    static func shortcutKey(for kind: HotKeyAction) -> String {
        "shortcut.\(kind.rawValue)"
    }

    /// What is stored for a shortcut the user removed. Not the same as nothing stored, which
    /// means the default shortcut.
    private static let unsetShortcut = "unset"

    /// Virtual key codes of keys fit in seven bits; anything above is not a key.
    private static let largestKeyCode: UInt32 = 127

    private struct Values: Sendable {
        /// An action that has no entry has no shortcut: the user removed it.
        var shortcuts: [HotKeyAction: HotKeyBinding]
        var screenshotFolder: String?
        /// How many days the recent screenshots are kept; always inside
        /// `RecentRetention.allowedDays`.
        var recentRetentionDays: Int
        /// Whether a selected area is edited in place before it is delivered (F-014).
        var quickEditAfterSelection: Bool
        /// Whether a delivered screenshot also replaces the clipboard; the file is saved either way.
        var copyScreenshotToClipboard: Bool
        /// Whether the permission guide has ever appeared (F-017).
        var permissionGuideShown: Bool
        /// The color format the pixel inspector magnifier shows (F-021).
        var magnifierColorFormat: MagnifierColorFormat
        /// Whether SnapFlare keeps an icon in the menu bar (F-022).
        var menuBarIconVisible: Bool
        /// The language the interface speaks; "follow the system" until the user chooses.
        var uiLanguage: LanguagePreference
    }

    private let defaults: UserDefaults
    private let values: OSAllocatedUnfairLock<Values>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var shortcuts: [HotKeyAction: HotKeyBinding] = [:]
        for kind in HotKeyAction.allCases {
            shortcuts[kind] = Self.shortcut(for: kind, in: defaults)
        }
        values = OSAllocatedUnfairLock(
            initialState: Values(
                shortcuts: shortcuts, screenshotFolder: Self.folder(in: defaults),
                recentRetentionDays: Self.recentRetentionDays(in: defaults),
                quickEditAfterSelection: Self.quickEditAfterSelection(in: defaults),
                copyScreenshotToClipboard: Self.copyScreenshotToClipboard(in: defaults),
                permissionGuideShown: Self.permissionGuideShown(in: defaults),
                magnifierColorFormat: Self.magnifierColorFormat(in: defaults),
                menuBarIconVisible: Self.menuBarIconVisible(in: defaults),
                uiLanguage: Self.storedUILanguage(in: defaults)))
    }

    /// The shortcuts of the actions that have one.
    var shortcuts: [HotKeyAction: HotKeyBinding] {
        values.withLock { $0.shortcuts }
    }

    /// The shortcut of an action; nil when the user removed it.
    func shortcut(for kind: HotKeyAction) -> HotKeyBinding? {
        values.withLock { $0.shortcuts[kind] }
    }

    func setShortcut(_ binding: HotKeyBinding?, for kind: HotKeyAction) {
        values.withLock { $0.shortcuts[kind] = binding }
        defaults.set(Self.stored(binding), forKey: Self.shortcutKey(for: kind))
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

    /// How many days the recent screenshots are kept: a week until the user chooses.
    var recentRetentionDays: Int {
        values.withLock { $0.recentRetentionDays }
    }

    /// Stores the days. A number outside `RecentRetention.allowedDays` is stored as the nearest one
    /// inside it.
    func setRecentRetentionDays(_ days: Int) {
        let days = RecentRetention.clamped(days: days)
        values.withLock { $0.recentRetentionDays = days }
        defaults.set(days, forKey: Self.recentRetentionDaysKey)
    }

    /// Whether a selected area, and a full-screen capture, wait for the user to edit and confirm
    /// them before they are delivered (F-014). Off until the user turns it on: nothing stored is
    /// off, and so is anything that is not a Boolean.
    var quickEditAfterSelection: Bool {
        values.withLock { $0.quickEditAfterSelection }
    }

    func setQuickEditAfterSelection(_ isOn: Bool) {
        values.withLock { $0.quickEditAfterSelection = isOn }
        defaults.set(isOn, forKey: Self.quickEditAfterSelectionKey)
    }

    /// Whether a screenshot delivery also copies the image to the clipboard. On until the user
    /// turns it off: a screenshot is still saved to the folder and kept among the recent ones.
    var copyScreenshotToClipboard: Bool {
        values.withLock { $0.copyScreenshotToClipboard }
    }

    func setCopyScreenshotToClipboard(_ isOn: Bool) {
        values.withLock { $0.copyScreenshotToClipboard = isOn }
        defaults.set(isOn, forKey: Self.copyScreenshotToClipboardKey)
    }

    /// Whether the permission guide has appeared on this Mac, once, in any way (F-017). The first
    /// start that finds the permission missing opens the guide of itself, if it never has; after
    /// that it is for the user to ask for it. False until `markPermissionGuideShown`.
    var permissionGuideShown: Bool {
        values.withLock { $0.permissionGuideShown }
    }

    /// Writes down that the guide has appeared. Nothing takes it back: to see the guide start by
    /// itself again, delete the key (`defaults delete`).
    func markPermissionGuideShown() {
        values.withLock { $0.permissionGuideShown = true }
        defaults.set(true, forKey: Self.permissionGuideShownKey)
    }

    /// The color format the magnifier card shows; persisted across launches (F-021).
    var magnifierColorFormat: MagnifierColorFormat {
        values.withLock { $0.magnifierColorFormat }
    }

    func setMagnifierColorFormat(_ format: MagnifierColorFormat) {
        values.withLock { $0.magnifierColorFormat = format }
        defaults.set(format.rawValue, forKey: Self.magnifierColorFormatKey)
    }

    /// Whether the menu bar keeps an icon of SnapFlare, whose menu holds the captures, the recent
    /// screenshots, Settings and Quit (F-022). On until the user turns it off: nothing stored is
    /// on, and so is anything that is not a Boolean.
    var menuBarIconVisible: Bool {
        values.withLock { $0.menuBarIconVisible }
    }

    func setMenuBarIconVisible(_ isVisible: Bool) {
        values.withLock { $0.menuBarIconVisible = isVisible }
        defaults.set(isVisible, forKey: Self.menuBarIconVisibleKey)
    }

    /// The language the interface speaks (F-009, ADR-057). "Follow the system" until the user
    /// chooses; a stored value that is not a known language means the same.
    var uiLanguage: LanguagePreference {
        values.withLock { $0.uiLanguage }
    }

    func setUiLanguage(_ language: LanguagePreference) {
        values.withLock { $0.uiLanguage = language }
        defaults.set(language.rawValue, forKey: Self.uiLanguageKey)
    }

    // MARK: - Stored form

    /// "unset" for no shortcut, otherwise "<key code>:<Carbon modifier mask>".
    static func stored(_ binding: HotKeyBinding?) -> String {
        guard let binding else { return unsetShortcut }
        return "\(binding.keyCode):\(binding.modifiers.carbonMask)"
    }

    /// Nothing stored, or something that cannot be used as a global shortcut, means the default
    /// of that action.
    private static func shortcut(
        for kind: HotKeyAction, in defaults: UserDefaults
    ) -> HotKeyBinding? {
        guard let text = defaults.object(forKey: shortcutKey(for: kind)) as? String else {
            return kind.defaultBinding
        }
        if text == unsetShortcut { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let keyCode = UInt32(parts[0]), keyCode <= largestKeyCode,
            let mask = Int(parts[1])
        else { return kind.defaultBinding }
        let binding = HotKeyBinding(keyCode: keyCode, modifiers: .init(carbonMask: mask))
        return binding.isAcceptable ? binding : kind.defaultBinding
    }

    /// The days the recent screenshots are kept that `defaults` holds. Nothing stored, or something
    /// that is not a whole number of days inside the range, means a week: a stored value that
    /// makes no sense does not say what the user wanted, so it is not brought into the range.
    ///
    /// Not private: the store the app uses reads it each time its rules apply, so that a change
    /// is in effect at the next pruning.
    static func recentRetentionDays(in defaults: UserDefaults) -> Int {
        guard let days = defaults.object(forKey: recentRetentionDaysKey) as? Int,
            RecentRetention.allowedDays.contains(days)
        else { return RecentRetention.standardDays }
        return days
    }

    /// Only a stored Boolean counts: anything else, a string or a number a hand wrote there, is
    /// off, which is what the user has until they turn it on.
    private static func quickEditAfterSelection(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: quickEditAfterSelectionKey) as? Bool ?? false
    }

    /// Only a stored Boolean counts; anything else is the default, which for this one is on.
    private static func copyScreenshotToClipboard(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: copyScreenshotToClipboardKey) as? Bool ?? true
    }

    /// Only a stored Boolean counts, as with the switch above: anything else is not shown yet.
    private static func permissionGuideShown(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: permissionGuideShownKey) as? Bool ?? false
    }

    /// Only a stored Boolean counts, as with the switches above: anything else is the default,
    /// which for this one is on (F-022).
    private static func menuBarIconVisible(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: menuBarIconVisibleKey) as? Bool ?? true
    }

    /// The stored language choice, read without building the preference cache: for text shown
    /// before the settings are ready (F-025). A value that is not a known language follows the system.
    static func storedUILanguage(in defaults: UserDefaults) -> LanguagePreference {
        LanguagePreference(rawValue: defaults.string(forKey: uiLanguageKey) ?? "") ?? .system
    }

    private static func folder(in defaults: UserDefaults) -> String? {
        guard let path = defaults.object(forKey: screenshotFolderKey) as? String, !path.isEmpty
        else { return nil }
        return path
    }

    private static func magnifierColorFormat(in defaults: UserDefaults) -> MagnifierColorFormat {
        guard
            let raw = defaults.object(forKey: magnifierColorFormatKey) as? Int,
            let format = MagnifierColorFormat(rawValue: raw)
        else { return .hex }
        return format
    }
}
