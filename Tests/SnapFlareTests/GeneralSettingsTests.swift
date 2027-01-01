import Foundation
import Testing

@testable import SnapFlare

/// Stand-ins for the preferences, the system settings, the file system, the folder panel and
/// Finder. Nothing here touches a real folder or opens a window.
private final class Fake: @unchecked Sendable {
    /// The folder chosen in Settings, as the preferences hold it.
    var custom: String?
    /// The folder of the system screenshot settings.
    var system: String?
    /// The folders that exist.
    var existing: Set<String> = []
    /// What the folder panel answers: nil is the user cancelling it.
    var picked: URL?
    var saved: [String?] = []
    var savedClipboard: [Bool] = []
    var revealed: [URL] = []
    /// How many times the app was asked to quit.
    var quits = 0
    /// How many recent screenshots there are, for the button that clears them.
    var recentCount = 0

    static let desktop = URL(fileURLWithPath: "/Users/tester/Desktop", isDirectory: true)

    @MainActor
    func makeSettings(
        recents: RecentsSettings = .preview(), quickEdit: QuickEditSettings = .preview(),
        menuBar: MenuBarSettings = .preview(), copyToClipboard: Bool = true
    ) -> GeneralSettings {
        GeneralSettings(
            location: ScreenshotLocation(
                preference: { [self] in system },
                desktop: { Self.desktop },
                isFolder: { [self] in existing.contains($0.path) },
                custom: { [self] in custom }),
            setFolder: { [self] path in
                saved.append(path)
                custom = path
            },
            pickFolder: { [self] in picked },
            reveal: { [self] in revealed.append($0) },
            recents: recents, quickEdit: quickEdit, menuBar: menuBar,
            language: .preview(),
            copyToClipboard: copyToClipboard,
            setCopyToClipboard: { [self] in savedClipboard.append($0) },
            quit: { [self] in quits += 1 })
    }
}

@MainActor
@Suite("GeneralSettings")
struct GeneralSettingsTests {
    @Test("the page holds the switch of the menu bar, as the app made it (F-022)")
    func holdsTheMenuBarSwitch() {
        let fake = Fake()
        let switchSetting = MenuBarSettings.preview(isOn: false)
        let settings = fake.makeSettings(menuBar: switchSetting)
        #expect(settings.menuBar === switchSetting)

        settings.menuBar.set(true)
        #expect(settings.menuBar.isOn)
    }

    @Test("the clipboard switch changes the page and stores only a real change")
    func clipboardSwitch() {
        let fake = Fake()
        let settings = fake.makeSettings()
        #expect(settings.copyToClipboard)

        settings.setCopyToClipboard(false)
        #expect(settings.copyToClipboard == false)
        settings.setCopyToClipboard(false)
        settings.setCopyToClipboard(true)

        #expect(settings.copyToClipboard)
        #expect(fake.savedClipboard == [false, true])
    }

    @Test("by default it follows the system: the Desktop when the system has no folder")
    func followsTheSystemDesktop() {
        let location = Fake().makeSettings().location

        #expect(location.source == .system)
        #expect(location.path == "/Users/tester/Desktop")
        #expect(location.fallbackPath == nil)
        #expect(location.revealURL == Fake.desktop)
    }

    @Test("it follows the folder of the system screenshot settings when there is one")
    func followsTheSystemFolder() {
        let fake = Fake()
        fake.system = "/Users/tester/Shots"
        fake.existing = ["/Users/tester/Shots"]

        let location = fake.makeSettings().location

        #expect(location.source == .system)
        #expect(location.path == "/Users/tester/Shots")
    }

    @Test("a folder chosen in Settings is shown as the folder, from the user's own choice")
    func showsTheChosenFolder() {
        let fake = Fake()
        fake.custom = "/Users/tester/Mine"
        fake.existing = ["/Users/tester/Mine"]

        let location = fake.makeSettings().location

        #expect(location.source == .custom)
        #expect(location.path == "/Users/tester/Mine")
        #expect(location.fallbackPath == nil)
        #expect(location.revealURL?.path == "/Users/tester/Mine")
    }

    @Test("a chosen folder that is gone is still shown, with where the screenshots go instead")
    func showsAChosenFolderThatIsGone() {
        let fake = Fake()
        fake.custom = "/Users/tester/Gone"
        fake.system = "/Users/tester/Shots"
        fake.existing = ["/Users/tester/Shots"]

        let location = fake.makeSettings().location

        #expect(location.source == .custom)
        #expect(location.path == "/Users/tester/Gone")
        #expect(location.fallbackPath == "/Users/tester/Shots")
        // There is nothing to show in Finder.
        #expect(location.revealURL == nil)
    }

    @Test("the home folder is written as a tilde, in the folder and in the fallback")
    func abbreviatesTheHomeFolder() {
        let fake = Fake()
        fake.custom = NSHomeDirectory() + "/Gone"
        fake.system = NSHomeDirectory() + "/Shots"
        fake.existing = [NSHomeDirectory() + "/Shots"]

        let location = fake.makeSettings().location

        #expect(location.path == "~/Gone")
        #expect(location.fallbackPath == "~/Shots")
    }

    @Test("choosing a folder in the panel makes it the folder and saves its path")
    func choosing() {
        let fake = Fake()
        fake.picked = URL(fileURLWithPath: "/Users/tester/Mine", isDirectory: true)
        fake.existing = ["/Users/tester/Mine"]
        let settings = fake.makeSettings()

        settings.choose()

        #expect(fake.saved == ["/Users/tester/Mine"])
        #expect(settings.location.source == .custom)
        #expect(settings.location.path == "/Users/tester/Mine")
    }

    @Test("cancelling the panel changes nothing")
    func cancelling() {
        let fake = Fake()
        fake.custom = "/Users/tester/Mine"
        fake.existing = ["/Users/tester/Mine"]
        fake.picked = nil
        let settings = fake.makeSettings()

        settings.choose()

        #expect(fake.saved.isEmpty)
        #expect(settings.location.path == "/Users/tester/Mine")
    }

    @Test("going back to the system forgets the chosen folder")
    func usingTheSystemAgain() {
        let fake = Fake()
        fake.custom = "/Users/tester/Mine"
        fake.existing = ["/Users/tester/Mine"]
        let settings = fake.makeSettings()

        settings.useSystem()

        #expect(fake.saved == [nil])
        #expect(settings.location.source == .system)
        #expect(settings.location.path == "/Users/tester/Desktop")
    }

    @Test("Show in Finder opens the folder in use, and does nothing when there is none")
    func revealing() {
        let fake = Fake()
        fake.custom = "/Users/tester/Mine"
        fake.existing = ["/Users/tester/Mine"]
        let settings = fake.makeSettings()

        settings.reveal()
        #expect(fake.revealed.map(\.path) == ["/Users/tester/Mine"])

        fake.existing = []
        settings.refresh()
        settings.reveal()
        #expect(fake.revealed.count == 1)
    }

    @Test("looking again picks up what changed outside the page")
    func refreshing() {
        let fake = Fake()
        fake.custom = "/Users/tester/Mine"
        fake.existing = ["/Users/tester/Mine"]
        let settings = fake.makeSettings()
        #expect(settings.location.fallbackPath == nil)

        // The folder is renamed, or the disk it is on is ejected.
        fake.existing = []
        settings.refresh()
        #expect(settings.location.fallbackPath == "/Users/tester/Desktop")

        // And it comes back.
        fake.existing = ["/Users/tester/Mine"]
        settings.refresh()
        #expect(settings.location.fallbackPath == nil)
    }

    @Test("the page holds the setting of how long the recent screenshots are kept")
    func holdsTheRecentsSetting() {
        let recents = RecentsSettings.preview(days: 30)

        let settings = Fake().makeSettings(recents: recents)

        #expect(settings.recents === recents)
        #expect(settings.recents.days == 30)
    }

    @Test("the page holds the switch of the editing in place after a selection")
    func holdsTheQuickEditSetting() {
        let quickEdit = QuickEditSettings.preview(isOn: true)

        let settings = Fake().makeSettings(quickEdit: quickEdit)

        #expect(settings.quickEdit === quickEdit)
        #expect(settings.quickEdit.isOn)
    }

    @Test("Quit quits the app, once, and does nothing else")
    func quitting() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.quit()

        #expect(fake.quits == 1)
        #expect(fake.saved.isEmpty)
    }

    @Test("an app that was not asked to quit has not quit")
    func notQuitting() {
        let fake = Fake()
        let settings = fake.makeSettings()

        settings.refresh()

        #expect(fake.quits == 0)
    }

    @Test("looking again reads the number of recent screenshots again, for the button that clears")
    func refreshingReadsTheRecentCount() {
        let fake = Fake()
        let recents = RecentsSettings(
            days: 7, save: { _ in }, affected: { _, _ in 0 }, confirm: { _, _ in true },
            applied: {}, count: { fake.recentCount })
        let settings = fake.makeSettings(recents: recents)
        #expect(recents.recentCount == 0)

        fake.recentCount = 3
        settings.refresh()

        #expect(recents.recentCount == 3)
    }
}
