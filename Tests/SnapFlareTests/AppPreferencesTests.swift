import Carbon.HIToolbox
import Foundation
import Testing

@testable import SnapFlare

/// These tests use a `UserDefaults` suite of their own, never the real preferences of the app.
@Suite("AppPreferences")
struct AppPreferencesTests {
    private static let f13 = HotKeyBinding(
        keyCode: UInt32(kVK_F13), modifiers: [.command, .shift])

    @Test("with nothing stored the shortcut is the default and the folder follows the system")
    func nothingStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        #expect(preferences.captureShortcut == .fullScreen)
        #expect(preferences.screenshotFolder == nil)
    }

    @Test("a shortcut the user chose is read back by the next launch")
    func shortcutRoundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        AppPreferences(defaults: temporary.defaults).setCaptureShortcut(Self.f13)

        #expect(AppPreferences(defaults: temporary.defaults).captureShortcut == Self.f13)
    }

    @Test("a shortcut the user removed stays removed instead of becoming the default again")
    func unsetStaysUnset() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        AppPreferences(defaults: temporary.defaults).setCaptureShortcut(nil)

        #expect(AppPreferences(defaults: temporary.defaults).captureShortcut == nil)
    }

    @Test("the stored form of a shortcut is the key code and the Carbon modifier mask")
    func storedForm() {
        #expect(AppPreferences.stored(.fullScreen) == "2:6144")
        #expect(AppPreferences.stored(nil) == "unset")
        #expect(AppPreferences.stored(Self.f13) == "105:768")
    }

    @Test(
        "a stored shortcut that cannot be used means the default",
        arguments: [
            "", "none", "2", "2:", ":6144", "a:b", "2:6144:1", " 2:6144", "2:6144 ",
            "128:6144", "-1:6144",
            // No modifier at all, and shift alone: neither can be a global shortcut.
            "2:0", "2:512",
        ])
    func unusableShortcut(stored: String) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(stored, forKey: AppPreferences.captureShortcutKey)

        #expect(AppPreferences(defaults: temporary.defaults).captureShortcut == .fullScreen)
    }

    @Test("a stored shortcut of the wrong type means the default")
    func shortcutOfTheWrongType() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(5, forKey: AppPreferences.captureShortcutKey)
        #expect(AppPreferences(defaults: temporary.defaults).captureShortcut == .fullScreen)

        temporary.defaults.set([2, 6144], forKey: AppPreferences.captureShortcutKey)
        #expect(AppPreferences(defaults: temporary.defaults).captureShortcut == .fullScreen)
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
        preferences.setCaptureShortcut(Self.f13)

        temporary.defaults.set("/Users/tester/B", forKey: AppPreferences.screenshotFolderKey)
        temporary.defaults.set("unset", forKey: AppPreferences.captureShortcutKey)

        #expect(preferences.screenshotFolder == "/Users/tester/A")
        #expect(preferences.captureShortcut == Self.f13)
    }
}
