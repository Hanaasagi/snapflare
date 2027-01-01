import Carbon.HIToolbox
import Foundation
import Testing

@testable import SnapFlare

/// These tests use a `UserDefaults` suite of their own, never the real preferences of the app.
@Suite("AppPreferences")
struct AppPreferencesTests {
    private static let f13 = HotKeyBinding(
        keyCode: UInt32(kVK_F13), modifiers: [.command, .shift])

    @Test("with nothing stored every shortcut is its default and the folder follows the system")
    func nothingStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        for kind in HotKeyAction.allCases {
            #expect(preferences.shortcut(for: kind) == kind.defaultBinding)
        }
        #expect(
            preferences.shortcuts == [
                .region: .region, .fullScreen: .fullScreen, .recents: .recents,
            ])
        #expect(preferences.screenshotFolder == nil)
    }

    @Test("with nothing stored the menu bar keeps its icon (F-022)")
    func menuBarIconDefault() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        #expect(AppPreferences(defaults: temporary.defaults).menuBarIconVisible)

        // A value a hand wrote there that is not a Boolean is the default too.
        temporary.defaults.set("yes", forKey: AppPreferences.menuBarIconVisibleKey)
        #expect(AppPreferences(defaults: temporary.defaults).menuBarIconVisible)
    }

    @Test("turning the menu bar icon off is stored and read back (F-022)")
    func menuBarIconStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setMenuBarIconVisible(false)
        #expect(preferences.menuBarIconVisible == false)
        #expect(AppPreferences(defaults: temporary.defaults).menuBarIconVisible == false)

        preferences.setMenuBarIconVisible(true)
        #expect(AppPreferences(defaults: temporary.defaults).menuBarIconVisible)
    }

    @Test("with nothing stored a screenshot delivery copies to the clipboard")
    func clipboardCopyDefault() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        #expect(AppPreferences(defaults: temporary.defaults).copyScreenshotToClipboard)

        // A value a hand wrote there that is not a Boolean is the default too.
        temporary.defaults.set("yes", forKey: AppPreferences.copyScreenshotToClipboardKey)
        #expect(AppPreferences(defaults: temporary.defaults).copyScreenshotToClipboard)
    }

    @Test("turning the clipboard copy off is stored and read back")
    func clipboardCopyStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setCopyScreenshotToClipboard(false)
        #expect(preferences.copyScreenshotToClipboard == false)
        #expect(AppPreferences(defaults: temporary.defaults).copyScreenshotToClipboard == false)

        preferences.setCopyScreenshotToClipboard(true)
        #expect(AppPreferences(defaults: temporary.defaults).copyScreenshotToClipboard)
    }

    @Test("with nothing stored the window capture has no shortcut, as it has no default (F-012)")
    func windowHasNoShortcutUntilOneIsStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: .window) == nil)

        // Control-Option-S, which an earlier version gave to the window capture: a user who
        // recorded it keeps it, as any other one the user recorded.
        temporary.defaults.set("1:6144", forKey: AppPreferences.shortcutKey(for: .window))

        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: .window) == .window)
    }

    @Test("with nothing stored the scrolling capture has no shortcut, as it has no default (F-012)")
    func scrollingHasNoShortcutUntilOneIsStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: .scroll) == nil)

        // Control-Option-F, which an earlier version gave to the scrolling capture.
        let earlier = HotKeyBinding(keyCode: 0x03, modifiers: [.control, .option])
        temporary.defaults.set("3:6144", forKey: AppPreferences.shortcutKey(for: .scroll))

        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: .scroll) == earlier)
    }

    @Test(
        "a shortcut the user chose is read back by the next launch",
        arguments: HotKeyAction.allCases)
    func shortcutRoundTrip(kind: HotKeyAction) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        AppPreferences(defaults: temporary.defaults).setShortcut(Self.f13, for: kind)

        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: kind) == Self.f13)
    }

    @Test(
        "a shortcut the user removed stays removed instead of becoming the default again",
        arguments: HotKeyAction.allCases)
    func unsetStaysUnset(kind: HotKeyAction) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        AppPreferences(defaults: temporary.defaults).setShortcut(nil, for: kind)

        let reread = AppPreferences(defaults: temporary.defaults)
        #expect(reread.shortcut(for: kind) == nil)
        #expect(reread.shortcuts[kind] == nil)
    }

    @Test("the shortcuts do not touch each other")
    func shortcutsAreIndependent() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setShortcut(Self.f13, for: .region)
        preferences.setShortcut(.window, for: .window)
        preferences.setShortcut(nil, for: .fullScreen)

        let reread = AppPreferences(defaults: temporary.defaults)
        #expect(reread.shortcut(for: .region) == Self.f13)
        #expect(reread.shortcut(for: .window) == .window)
        #expect(reread.shortcut(for: .fullScreen) == nil)
        #expect(reread.shortcut(for: .scroll) == nil)
        #expect(reread.shortcut(for: .recents) == .recents)
        #expect(reread.shortcuts == [.region: Self.f13, .window: .window, .recents: .recents])
    }

    @Test("each shortcut is stored under a key of its own")
    func keys() {
        #expect(AppPreferences.shortcutKey(for: .region) == "shortcut.region")
        #expect(AppPreferences.shortcutKey(for: .window) == "shortcut.window")
        #expect(AppPreferences.shortcutKey(for: .fullScreen) == "shortcut.fullScreen")
        #expect(AppPreferences.shortcutKey(for: .scroll) == "shortcut.scroll")
        #expect(AppPreferences.shortcutKey(for: .recents) == "shortcut.recents")
    }

    @Test("the shortcut of an earlier version is not carried over: its key is not read")
    func earlierKeyIsIgnored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("105:768", forKey: "captureShortcut")

        let preferences = AppPreferences(defaults: temporary.defaults)

        #expect(preferences.shortcut(for: .fullScreen) == .fullScreen)
    }

    @Test("the stored form of a shortcut is the key code and the Carbon modifier mask")
    func storedForm() {
        #expect(AppPreferences.stored(.fullScreen) == "2:6144")
        #expect(AppPreferences.stored(nil) == "unset")
        #expect(AppPreferences.stored(Self.f13) == "105:768")
    }

    @Test(
        "a stored shortcut that cannot be used means the default of that shortcut",
        arguments: [
            "", "none", "2", "2:", ":6144", "a:b", "2:6144:1", " 2:6144", "2:6144 ",
            "128:6144", "-1:6144",
            // A key that types something, with no modifier at all and with shift alone: neither
            // can be a global shortcut. A function key can, and is tested below.
            "2:0", "2:512",
        ], HotKeyAction.allCases)
    func unusableShortcut(stored: String, kind: HotKeyAction) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(stored, forKey: AppPreferences.shortcutKey(for: kind))

        #expect(
            AppPreferences(defaults: temporary.defaults).shortcut(for: kind) == kind.defaultBinding)
    }

    @Test("a stored function key with no modifier is kept as the user recorded it (ADR-038)")
    func aPlainFunctionKeyIsKept() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let f1 = HotKeyBinding(keyCode: UInt32(kVK_F1), modifiers: [])

        #expect(AppPreferences.stored(f1) == "122:0")
        temporary.defaults.set(
            AppPreferences.stored(f1), forKey: AppPreferences.shortcutKey(for: .fullScreen))

        #expect(AppPreferences(defaults: temporary.defaults).shortcut(for: .fullScreen) == f1)
    }

    @Test(
        "a stored shortcut of the wrong type means the default",
        arguments: HotKeyAction.allCases)
    func shortcutOfTheWrongType(kind: HotKeyAction) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let key = AppPreferences.shortcutKey(for: kind)
        temporary.defaults.set(5, forKey: key)
        #expect(
            AppPreferences(defaults: temporary.defaults).shortcut(for: kind) == kind.defaultBinding)

        temporary.defaults.set([2, 6144], forKey: key)
        #expect(
            AppPreferences(defaults: temporary.defaults).shortcut(for: kind) == kind.defaultBinding)
    }

    @Test("a stored shortcut that cannot be used leaves the others as they were")
    func unusableShortcutIsLocal() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("garbage", forKey: AppPreferences.shortcutKey(for: .region))
        temporary.defaults.set("unset", forKey: AppPreferences.shortcutKey(for: .window))
        temporary.defaults.set(
            AppPreferences.stored(Self.f13), forKey: AppPreferences.shortcutKey(for: .fullScreen))

        let preferences = AppPreferences(defaults: temporary.defaults)

        #expect(preferences.shortcut(for: .region) == .region)
        #expect(preferences.shortcut(for: .window) == nil)
        #expect(preferences.shortcut(for: .fullScreen) == Self.f13)
    }

    @Test("the folder the user chose is read back, and clearing it follows the system again")
    func folderRoundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setScreenshotFolder("/Users/tester/Shots")
        #expect(preferences.screenshotFolder == "/Users/tester/Shots")
        #expect(
            AppPreferences(defaults: temporary.defaults).screenshotFolder == "/Users/tester/Shots")

        preferences.setScreenshotFolder(nil)
        #expect(preferences.screenshotFolder == nil)
        #expect(AppPreferences(defaults: temporary.defaults).screenshotFolder == nil)
        #expect(temporary.defaults.object(forKey: AppPreferences.screenshotFolderKey) == nil)
    }

    @Test("a stored folder that is empty or not text means following the system")
    func unusableFolder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        temporary.defaults.set("", forKey: AppPreferences.screenshotFolderKey)
        #expect(AppPreferences(defaults: temporary.defaults).screenshotFolder == nil)

        temporary.defaults.set(5, forKey: AppPreferences.screenshotFolderKey)
        #expect(AppPreferences(defaults: temporary.defaults).screenshotFolder == nil)
    }

    @Test("the values held are the truth: a change made behind the app's back is not picked up")
    func heldValuesWin() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)
        preferences.setScreenshotFolder("/Users/tester/A")
        preferences.setShortcut(Self.f13, for: .window)

        temporary.defaults.set("/Users/tester/B", forKey: AppPreferences.screenshotFolderKey)
        temporary.defaults.set("unset", forKey: AppPreferences.shortcutKey(for: .window))

        #expect(preferences.screenshotFolder == "/Users/tester/A")
        #expect(preferences.shortcut(for: .window) == Self.f13)
    }

    // MARK: - How long the recent screenshots are kept

    @Test("with nothing stored the recent screenshots are kept for a week")
    func retentionDefault() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        #expect(AppPreferences(defaults: temporary.defaults).recentRetentionDays == 7)
        #expect(temporary.defaults.object(forKey: AppPreferences.recentRetentionDaysKey) == nil)
    }

    @Test("the days that were chosen are read back by the next launch")
    func retentionRoundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setRecentRetentionDays(30)

        #expect(preferences.recentRetentionDays == 30)
        #expect(temporary.defaults.integer(forKey: AppPreferences.recentRetentionDaysKey) == 30)
        #expect(AppPreferences(defaults: temporary.defaults).recentRetentionDays == 30)
    }

    @Test("stored days outside 1 to 365, or that are not a whole number, mean a week")
    func unusableRetention() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let key = AppPreferences.recentRetentionDaysKey

        let unusable: [Any] = [0, -3, 366, 100_000, "30", "seven", 7.5]
        for stored in unusable {
            temporary.defaults.set(stored, forKey: key)
            #expect(
                AppPreferences(defaults: temporary.defaults).recentRetentionDays == 7,
                "\(stored) should mean a week")
        }

        // The ends of the range are usable.
        for stored in [1, 365] {
            temporary.defaults.set(stored, forKey: key)
            #expect(AppPreferences(defaults: temporary.defaults).recentRetentionDays == stored)
        }
    }

    @Test("days outside 1 to 365 are stored as the nearest ones inside")
    func retentionIsClampedWhenSet() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setRecentRetentionDays(0)
        #expect(preferences.recentRetentionDays == 1)
        #expect(temporary.defaults.integer(forKey: AppPreferences.recentRetentionDaysKey) == 1)

        preferences.setRecentRetentionDays(1_000)
        #expect(preferences.recentRetentionDays == 365)
        #expect(temporary.defaults.integer(forKey: AppPreferences.recentRetentionDaysKey) == 365)
    }

    @Test("the days held are the truth, and a change of them does not touch the other values")
    func retentionIsHeldAndSeparate() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)
        preferences.setScreenshotFolder("/Users/tester/A")
        preferences.setRecentRetentionDays(14)

        temporary.defaults.set(90, forKey: AppPreferences.recentRetentionDaysKey)

        #expect(preferences.recentRetentionDays == 14)
        #expect(preferences.screenshotFolder == "/Users/tester/A")
        #expect(preferences.shortcut(for: .region) == HotKeyAction.region.defaultBinding)
    }

    // MARK: - Editing in place after a selection

    @Test("with nothing stored a selection is delivered at once, as it always was (F-014)")
    func quickEditIsOffByDefault() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection == false)
        #expect(temporary.defaults.object(forKey: AppPreferences.quickEditAfterSelectionKey) == nil)
    }

    @Test("the switch is read back by the next launch, on and off")
    func quickEditRoundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setQuickEditAfterSelection(true)

        #expect(preferences.quickEditAfterSelection)
        #expect(temporary.defaults.bool(forKey: AppPreferences.quickEditAfterSelectionKey))
        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection)

        preferences.setQuickEditAfterSelection(false)

        #expect(preferences.quickEditAfterSelection == false)
        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection == false)
    }

    @Test("only a stored Boolean can turn it on: a string or a number written by hand is off")
    func quickEditNeedsABoolean() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let key = AppPreferences.quickEditAfterSelectionKey

        let notBooleans: [Any] = ["YES", "true", "on", Data()]
        for stored in notBooleans {
            temporary.defaults.set(stored, forKey: key)
            #expect(
                AppPreferences(defaults: temporary.defaults).quickEditAfterSelection == false,
                "\(stored) should mean off")
        }
        temporary.defaults.set(true, forKey: key)
        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection)
    }

    @Test("the switch is stored under the name it was made with, and a choice made earlier is read")
    func quickEditKeyIsStable() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        // Spelled out: a name that is changed leaves every choice that was made behind.
        let name = "quickEditAfterSelection"

        AppPreferences(defaults: temporary.defaults).setQuickEditAfterSelection(true)
        #expect(temporary.defaults.object(forKey: name) as? Bool == true)

        temporary.defaults.set(false, forKey: name)
        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection == false)
        temporary.defaults.set(true, forKey: name)
        #expect(AppPreferences(defaults: temporary.defaults).quickEditAfterSelection)
    }

    @Test("the switch does not touch the other values, and they do not touch it")
    func quickEditIsSeparate() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)
        preferences.setScreenshotFolder("/Users/tester/A")
        preferences.setRecentRetentionDays(14)

        preferences.setQuickEditAfterSelection(true)

        #expect(preferences.screenshotFolder == "/Users/tester/A")
        #expect(preferences.recentRetentionDays == 14)

        preferences.setRecentRetentionDays(30)
        preferences.setScreenshotFolder(nil)

        #expect(preferences.quickEditAfterSelection)
    }
}
