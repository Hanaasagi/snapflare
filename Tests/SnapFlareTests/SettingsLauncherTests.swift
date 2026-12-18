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
    /// The application that was in front before SnapFlare came to the front, as the tracker of
    /// the app remembers it.
    var cameFrom: SettingsLauncher.Application?
    /// Whether the user is working in a window of SnapFlare when the launcher looks.
    var isInOwnWindow = false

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
            isSelfActive: { [self] in isSelfActive },
            cameFrom: { [self] in
                events.append("cameFrom")
                return cameFrom
            },
            isInOwnWindow: { [self] in isInOwnWindow })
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

    // MARK: Opened by opening the app again (F-015)

    @Test(
        "opened by opening the app again, SnapFlare is in front: the application it came from is the one before"
    )
    func reopenedGivesTheFocusBackToWhoWasBefore() {
        let fake = Fake()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        fake.cameFrom = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events == ["activate(Editor)"])
    }

    @Test(
        "an application in front is the one to go back to, without asking where SnapFlare came from"
    )
    func frontApplicationWinsOverCameFrom() {
        let fake = Fake()
        fake.frontmost = fake.application("Browser")
        fake.cameFrom = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)

        #expect(!fake.events.contains("cameFrom"))
        fake.events.removeAll()
        launcher.settingsClosed()

        #expect(fake.events == ["activate(Browser)"])
    }

    @Test("when the user is working in a window of SnapFlare there is no application to go back to")
    func inAnOwnWindowNobodyToGoBackTo() {
        let fake = Fake()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        fake.cameFrom = fake.application("Editor")
        fake.isInOwnWindow = true
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("when nothing is known of where SnapFlare came from, closing does nothing")
    func cameFromNobody() {
        let fake = Fake()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        fake.cameFrom = nil
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("the application that SnapFlare came from is not gone back to when it has quit")
    func cameFromHasQuit() {
        let fake = Fake()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        fake.cameFrom = fake.application("Editor")
        let launcher = fake.makeLauncher()
        fake.open(launcher)
        fake.events.removeAll()
        fake.quit = ["Editor"]

        launcher.settingsClosed()

        #expect(fake.events.isEmpty)
    }

    @Test("with no popover to close, opening opens the window and brings the app forward")
    func openingWithoutAPopover() {
        let fake = Fake()
        fake.frontmost = fake.application("Editor")
        let launcher = fake.makeLauncher()

        launcher.open(openSettings: { fake.events.append("openSettings") })

        #expect(fake.events == ["frontmost", "openSettings", "activateSelf"])
    }
}
