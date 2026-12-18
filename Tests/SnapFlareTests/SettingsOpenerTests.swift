import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// How the Settings window is opened without a view of the app on screen (F-015, ADR-049): the
/// opener keeps a view that is in no window, whose root hands over the action of its environment.
/// That the action opens the window of the real `Settings` scene is for L4: a test process has no
/// such scene, and no test calls the real action.
@MainActor
@Suite("SettingsOpener")
struct SettingsOpenerTests {
    /// A stand-in for the view that reads the action: it hands over what the test says, when the
    /// test says.
    @MainActor
    private final class Fixture {
        var installs = 0
        var hand: SettingsOpener.Hand?
        var calls: [String] = []
        /// Whether the stand-in hands an action over as it is installed, as the real view does.
        var handsOverAtOnce = true

        lazy var opener = SettingsOpener(install: { [unowned self] hand in
            installs += 1
            self.hand = hand
            if handsOverAtOnce { give("first") }
            return NSObject()
        })

        /// What the view does each time its body is evaluated.
        func give(_ name: String) {
            hand? { [unowned self] in calls.append(name) }
        }
    }

    @Test("starting makes the view that holds the action, once")
    func startsOnce() {
        let fixture = Fixture()

        fixture.opener.start()
        fixture.opener.start()

        #expect(fixture.installs == 1)
    }

    @Test("opening calls the action that the view handed over")
    func opensWithTheAction() {
        let fixture = Fixture()
        fixture.opener.start()

        fixture.opener.open()

        #expect(fixture.calls == ["first"])
        #expect(fixture.installs == 1)
    }

    @Test("a body that is evaluated again hands a new action over, and that one is called")
    func usesTheLatestAction() {
        let fixture = Fixture()
        fixture.opener.start()

        fixture.give("second")
        fixture.opener.open()

        #expect(fixture.calls == ["second"])
    }

    @Test("every open calls it again: an open window is brought forward")
    func opensEachTime() {
        let fixture = Fixture()
        fixture.opener.start()

        fixture.opener.open()
        fixture.opener.open()

        #expect(fixture.calls == ["first", "first"])
    }

    @Test("when the action never came, the view is made again once and the action is used")
    func installsAgainWhenTheActionIsMissing() {
        let fixture = Fixture()
        fixture.handsOverAtOnce = false
        fixture.opener.start()
        #expect(fixture.installs == 1)

        // The second view hands it over.
        fixture.handsOverAtOnce = true
        fixture.opener.open()

        #expect(fixture.installs == 2)
        #expect(fixture.calls == ["first"])
    }

    @Test("when it still does not come, opening does nothing and does not try for ever")
    func givesUp() {
        let fixture = Fixture()
        fixture.handsOverAtOnce = false
        fixture.opener.start()

        fixture.opener.open()

        #expect(fixture.installs == 2)
        #expect(fixture.calls.isEmpty)
    }

    @Test("opening before it was started starts it")
    func openBeforeStart() {
        let fixture = Fixture()

        fixture.opener.open()

        #expect(fixture.installs == 1)
        #expect(fixture.calls == ["first"])
    }

    // MARK: The view that reads the action

    @Test("a hosting view that is in no window hands the action over as it is laid out")
    func hostingViewHandsTheActionOver() {
        var received = 0
        let host = NSHostingView(rootView: SettingsActionHolder(hand: { _ in received += 1 }))
        host.frame = NSRect(x: 0, y: 0, width: 1, height: 1)

        host.layoutSubtreeIfNeeded()

        #expect(host.window == nil)
        #expect(received >= 1)
    }

    @Test("the opener's own view is one point by one, and is kept")
    func realHostingView() throws {
        var received = 0
        let kept = SettingsOpener.hostingView(hand: { _ in received += 1 })

        let host = try #require(kept as? NSHostingView<SettingsActionHolder>)
        #expect(host.frame.size == CGSize(width: 1, height: 1))
        #expect(host.window == nil)
        #expect(received >= 1)
    }
}
