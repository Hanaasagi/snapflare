import Testing

@testable import SnapFlare

/// Stand-ins for the windows, the popover and the other applications. Everything the launcher does
/// is written to `events`, in order, so that no test opens a window or switches an application.
@MainActor
private final class Fake {
    var events: [String] = []
    /// The application in front when the launcher looks.
    var frontmost: SettingsLauncher.Application?
    /// Whether SnapFlare is the application in front, when the Settings window closes.
    var isSelfActive = true
    /// Names of the applications that have quit.
    var quit: Set<String> = []

    func application(_ name: String, isThisApp: Bool = false) -> SettingsLauncher.Application {
        SettingsLauncher.Application(
            isThisApp: isThisApp,
            isRunning: { [self] in !quit.contains(name) },
            activate: { [self] in events.append("activate(\(name))") })
    }

    func makeLauncher() -> SettingsLauncher {
        SettingsLauncher(
            frontmost: { [self] in
                events.append("frontmost")
                return frontmost
            },
            activateSelf: { [self] in events.append("activateSelf") },
            isSelfActive: { [self] in isSelfActive })
    }

    func open(_ launcher: SettingsLauncher) {
        launcher.open(
            dismissPopover: { [self] in events.append("dismiss") },
            openSettings: { [self] in events.append("openSettings") })
    }
}

@MainActor
@Suite("SettingsLauncher")
struct SettingsLauncherTests {
    @Test("opening dismisses the popover, opens the window and brings the app forward, in order")
    func openingOrder() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")

        fake.open(fake.makeLauncher())

        // The application in front is looked at first: once the popover is gone it may change.
        #expect(fake.events == ["frontmost", "dismiss", "openSettings", "activateSelf"])
    }

    @Test("closing the window gives the keyboard back to the application that was in front")
    func closingGivesFocusBack() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events == ["activate(Editor)"])
    }

    @Test("closing the window does not take the focus from an application the user went to")
    func closingWhenTheUserLeft() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()
        fake.isSelfActive = false

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("closing the window does nothing when the application that was in front has quit")
    func closingWhenItQuit() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()
        fake.quit = ["Editor"]

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("closing the window does nothing when no application was in front")
    func closingWithNobodyBefore() {
        let fake = Fake()
        fake.frontmost = nil
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("SnapFlare itself is never the application to go back to")
    func neverGoesBackToItself() {
        let fake = Fake()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("what was remembered is used once: a second close does nothing")
    func usedOnce() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        launcher.settingsClosed()
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("opening again from another application goes back to that one")
    func openingAgainFromAnotherApplication() {
        let fake = Fake()
        let launcher = fake.makeLauncher()
        fake.frontmost = fake.application("Editor")
        fake.open(launcher)
        // The window stays open, the user goes to another application and opens it again.
        fake.frontmost = fake.application("Browser")
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events == ["activate(Browser)"])
    }

    @Test("opening again while SnapFlare is in front keeps the application from before")
    func openingAgainFromItself() {
        let fake = Fake()
        let launcher = fake.makeLauncher()
        fake.frontmost = fake.application("Editor")
        fake.open(launcher)
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events == ["activate(Editor)"])
    }
}
