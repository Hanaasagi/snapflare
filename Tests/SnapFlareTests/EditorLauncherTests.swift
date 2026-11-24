import Testing

@testable import SnapFlare

/// Stand-ins for the editor windows and the other applications. Everything the launcher does is
/// written to `events`, in order, so that no test opens a window or switches an application.
@MainActor
private final class Fake {
    /// A window the launcher was asked to open: what to call when it closes.
    final class Window {
        let onClose: () -> Void
        init(onClose: @escaping () -> Void) { self.onClose = onClose }
    }

    var events: [String] = []
    /// The application in front when the launcher looks.
    var frontmost: SettingsLauncher.Application?
    /// Whether SnapFlare is the application in front, when a window closes.
    var isSelfActive = true
    /// Names of the applications that have quit.
    var quit: Set<String> = []
    /// The windows opened, in order, and how many editors were open when each was.
    var windows: [Window] = []
    var openCounts: [Int] = []

    func application(_ name: String, isThisApp: Bool = false) -> SettingsLauncher.Application {
        SettingsLauncher.Application(
            isThisApp: isThisApp,
            isRunning: { [self] in !quit.contains(name) },
            activate: { [self] in events.append("activate(\(name))") })
    }

    func makeLauncher() -> EditorLauncher {
        EditorLauncher(
            frontmost: { [self] in
                events.append("frontmost")
                return frontmost
            },
            activateSelf: { [self] in events.append("activateSelf") },
            isSelfActive: { [self] in isSelfActive },
            openWindow: { [self] _, openCount, onClose in
                events.append("openWindow")
                openCounts.append(openCount)
                let window = Window(onClose: onClose)
                windows.append(window)
                return window
            })
    }

    func shot() -> Shot {
        Shot(image: TestImages.redBlue(width: 20, height: 10), scale: 1)
    }
}

@MainActor
@Suite("EditorLauncher")
struct EditorLauncherTests {
    @Test("opening looks at the front application first, then opens the window, then comes forward")
    func openingOrder() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")

        fake.makeLauncher().open(fake.shot())

        #expect(fake.events == ["frontmost", "openWindow", "activateSelf"])
    }

    @Test("closing the window gives the keyboard back to the application the user came from")
    func closingGivesFocusBack() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()

        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("it does not take the focus from an application the user has gone to since")
    func closingWhenTheUserLeft() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.events.removeAll()
        fake.isSelfActive = false

        fake.windows[0].onClose()

        #expect(fake.events.isEmpty)
    }

    @Test("an application that has quit is not woken")
    func closingWhenItQuit() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.events.removeAll()
        fake.quit = ["Safari"]

        fake.windows[0].onClose()

        #expect(fake.events.isEmpty)
    }

    @Test("with no application in front there is nobody to give the focus back to")
    func nobodyInFront() {
        let fake = Fake()
        fake.frontmost = nil
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()

        #expect(fake.events.isEmpty)
    }

    @Test("with two editors only the last one to close gives the focus back")
    func onlyTheLastOneGivesBack() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        // The first editor is in front now, and so is SnapFlare, when the second one opens.
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()
        #expect(fake.events.isEmpty)

        // The second editor never saw Safari itself, but it came from where the first one did.
        fake.windows[1].onClose()
        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("an editor opened from another application gives the focus back to that one")
    func eachRemembersItsOwn() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.frontmost = fake.application("Mail")
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[1].onClose()
        #expect(fake.events.isEmpty)
        fake.windows[0].onClose()
        // The one that closes last gives back to its own: Safari.
        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("the one that closes last gives back to its own application, whichever opened last")
    func lastToCloseGivesBackItsOwn() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.frontmost = fake.application("Mail")
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()
        fake.windows[1].onClose()

        #expect(fake.events == ["activate(Mail)"])
    }

    @Test("after the last window has closed the next one starts from scratch")
    func startsFresh() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.windows[0].onClose()

        fake.frontmost = fake.application("Notes")
        launcher.open(fake.shot())
        fake.events.removeAll()
        fake.windows[1].onClose()

        #expect(fake.events == ["activate(Notes)"])
    }

    @Test("every opening is a new window, and it is told how many are open already")
    func newWindowEachTime() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()

        launcher.open(fake.shot())
        launcher.open(fake.shot())
        launcher.open(fake.shot())
        fake.windows[1].onClose()
        launcher.open(fake.shot())

        #expect(fake.windows.count == 4)
        #expect(fake.openCounts == [0, 1, 2, 2])
    }

    @Test("a window that reports its closing twice is counted once")
    func closingTwice() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()
        fake.windows[0].onClose()
        #expect(fake.events.isEmpty)
        fake.windows[1].onClose()

        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("the launcher keeps a window alive until it closes")
    func keepsWindowsAlive() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        weak let window = fake.windows[0]
        let onClose = fake.windows[0].onClose
        fake.windows.removeAll()

        #expect(window != nil)
        onClose()
        #expect(window == nil)
    }

    // MARK: An editor whose screenshot has to be read first

    /// The system brings an app forward for a click, not for what the app does a moment after
    /// one. A screenshot that is read in the background would find the click long over, so the app
    /// comes forward when the click is handled (L4, 2026-11-24: an editor opened from the popover
    /// stayed behind the other windows).
    @Test("an editor that waits for its screenshot comes forward at once, after looking")
    func beginningComesForwardAtOnce() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")

        fake.makeLauncher().beginOpening()

        #expect(fake.events == ["frontmost", "activateSelf"])
    }

    @Test("the window that opens afterwards gives back to the application in front when it began")
    func beginningRemembersTheApplication() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        // SnapFlare is in front by the time the screenshot has been read.
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        launcher.open(fake.shot())
        fake.events.removeAll()

        fake.windows[0].onClose()

        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("the window asks to come forward again when it opens, and does not look who is in front")
    func openingAfterBeginningActivatesAgain() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        fake.events.removeAll()

        launcher.open(fake.shot())

        #expect(fake.events == ["openWindow", "activateSelf"])
    }

    @Test("an opening that fails gives the focus back to the application the user came from")
    func abandoningGivesFocusBack() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        fake.events.removeAll()

        launcher.abandonOpening()

        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("it does not take the focus from an application the user has gone to since")
    func abandoningWhenTheUserLeft() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        fake.events.removeAll()
        fake.isSelfActive = false

        launcher.abandonOpening()

        #expect(fake.events.isEmpty)
    }

    @Test("an application that has quit is not woken by an opening that fails")
    func abandoningWhenItQuit() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        fake.events.removeAll()
        fake.quit = ["Safari"]

        launcher.abandonOpening()

        #expect(fake.events.isEmpty)
    }

    @Test("an opening that fails takes nothing from an editor that is open")
    func abandoningWithAnEditorOpen() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        // SnapFlare is in front, because the first editor is.
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        launcher.beginOpening()
        fake.events.removeAll()

        launcher.abandonOpening()

        #expect(fake.events.isEmpty)
        // The first editor still gives back to where it came from.
        fake.windows[0].onClose()
        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("with two editors on their way, the failure of one gives nothing back")
    func abandoningWithAnotherOnItsWay() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.beginOpening()
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        launcher.beginOpening()
        fake.events.removeAll()

        launcher.abandonOpening()
        #expect(fake.events.isEmpty)

        // The other one opens, and still came from Safari, though the second click saw SnapFlare.
        launcher.open(fake.shot())
        fake.events.removeAll()
        fake.windows[0].onClose()
        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("closing the last editor gives nothing back while another one is on its way")
    func closingWhileAnotherIsOnItsWay() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()
        launcher.open(fake.shot())
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        launcher.beginOpening()
        fake.events.removeAll()

        fake.windows[0].onClose()

        #expect(fake.events.isEmpty)
        // When it opens and closes, the focus goes back to where the first one came from.
        launcher.open(fake.shot())
        fake.events.removeAll()
        fake.windows[1].onClose()
        #expect(fake.events == ["activate(Safari)"])
    }

    @Test("abandoning when nothing was begun does nothing")
    func abandoningWithoutBeginning() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let launcher = fake.makeLauncher()

        launcher.abandonOpening()

        #expect(fake.events.isEmpty)
    }

    @Test("it and the launcher of the Settings window do not disturb each other")
    func apartFromSettings() {
        let fake = Fake()
        fake.frontmost = fake.application("Safari")
        let settings = SettingsLauncher(
            frontmost: { [fake] in fake.frontmost },
            activateSelf: { [fake] in fake.events.append("settings activateSelf") },
            isSelfActive: { [fake] in fake.isSelfActive })
        let editors = fake.makeLauncher()
        settings.open(dismissPopover: {}, openSettings: {})

        // The Settings window is in front, so SnapFlare is, when an editor opens.
        fake.frontmost = fake.application("SnapFlare", isThisApp: true)
        editors.open(fake.shot())
        fake.events.removeAll()

        // The editor came from SnapFlare itself: nobody to give back to, and Settings is still open.
        fake.windows[0].onClose()
        #expect(fake.events.isEmpty)
        settings.settingsClosed()
        #expect(fake.events == ["activate(Safari)"])
    }
}
