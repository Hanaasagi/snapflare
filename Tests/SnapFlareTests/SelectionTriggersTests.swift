import AppKit
import Testing

@testable import SnapFlare

@MainActor
@Suite("SelectionTriggers")
struct SelectionTriggersTests {
    private let ownPID: pid_t = 900

    /// Triggers on two private notification centers, handled where they are posted, so that a test
    /// can post a notification and look at the result at once. The system's centers are never
    /// involved.
    @MainActor
    private final class Fixture {
        let workspace = NotificationCenter()
        let app = NotificationCenter()
        let triggers: SelectionTriggers
        var count = 0

        init(ownPID: pid_t) {
            triggers = SelectionTriggers.notifications(
                workspace: workspace, app: app, ownPID: ownPID, queue: nil,
                activatedPID: { $0.userInfo?["pid"] as? pid_t })
        }

        func start() {
            triggers.start { [self] in count += 1 }
        }

        func activate(_ pid: pid_t?) {
            workspace.post(
                name: NSWorkspace.didActivateApplicationNotification, object: nil,
                userInfo: pid.map { ["pid": $0] })
        }
    }

    @Test("a change of the desktop space is a trigger")
    func spaceChange() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.workspace.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)

        #expect(fixture.count == 1)
    }

    @Test("a change of the displays is a trigger")
    func displayChange() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)

        #expect(fixture.count == 1)
    }

    @Test("another app coming to the front is a trigger")
    func anotherAppActivates() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.activate(500)

        #expect(fixture.count == 1)
    }

    @Test("this app coming to the front is not: a region session does that itself")
    func ownAppActivates() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.activate(ownPID)

        #expect(fixture.count == 0)
    }

    @Test("an activation that names no app is not a trigger")
    func activationWithoutAnApp() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.activate(nil)

        #expect(fixture.count == 0)
    }

    @Test("a notification is not a trigger when it comes from the wrong place")
    func wrongCenter() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        // Space changes are posted by the workspace, display changes by the app.
        fixture.app.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        fixture.workspace.post(
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        fixture.app.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)

        #expect(fixture.count == 0)
    }

    @Test("every trigger is reported, so the session can see the first and ignore the rest")
    func everyTriggerIsReported() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()

        fixture.activate(500)
        fixture.activate(501)
        fixture.workspace.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)

        #expect(fixture.count == 3)
    }

    @Test("nothing is a trigger before the start or after the stop")
    func outsideTheSession() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.activate(500)
        #expect(fixture.count == 0)

        fixture.start()
        fixture.triggers.stop()
        fixture.activate(500)
        fixture.workspace.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        fixture.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)

        #expect(fixture.count == 0)
    }

    @Test("starting again does not watch twice")
    func startTwice() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.start()
        fixture.start()

        fixture.activate(500)

        #expect(fixture.count == 1)
    }

    @Test("stopping with nothing started does nothing")
    func stopWithoutStart() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.triggers.stop()
        fixture.start()
        fixture.activate(500)
        #expect(fixture.count == 1)
    }
}
