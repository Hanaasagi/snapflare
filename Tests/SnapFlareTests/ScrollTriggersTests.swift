import AppKit
import Testing

@testable import SnapFlare

@MainActor
@Suite("ScrollTriggers")
struct ScrollTriggersTests {
    /// Triggers on a private notification center, handled where it is posted, so that a test can
    /// post a notification and look at the result at once. The system's centers are never
    /// involved.
    @MainActor
    private final class Fixture {
        let center = NotificationCenter()
        let triggers: ScrollTriggers
        var count = 0

        init() {
            triggers = ScrollTriggers.notifications(center: center, queue: nil)
        }

        func start() {
            triggers.start { [self] in count += 1 }
        }

        func displaysChanged() {
            center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
    }

    @Test("a change of the displays is a trigger, each time it happens")
    func displayChange() {
        let fixture = Fixture()
        fixture.start()

        fixture.displaysChanged()
        fixture.displaysChanged()

        #expect(fixture.count == 2)
    }

    @Test("another app coming to the front and another desktop space are not triggers")
    func theRestIsIgnored() {
        let fixture = Fixture()
        fixture.start()

        fixture.center.post(
            name: NSWorkspace.didActivateApplicationNotification, object: nil,
            userInfo: ["pid": pid_t(1)])
        fixture.center.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)

        #expect(fixture.count == 0)
    }

    @Test("nothing is reported before it starts or after it stops")
    func startAndStop() {
        let fixture = Fixture()
        fixture.displaysChanged()
        #expect(fixture.count == 0)

        fixture.start()
        fixture.triggers.stop()
        fixture.displaysChanged()
        #expect(fixture.count == 0)
    }

    @Test("stopping what was never started does nothing, and stopping twice is fine")
    func stoppingWithoutWatching() {
        let fixture = Fixture()
        fixture.triggers.stop()
        fixture.start()
        fixture.triggers.stop()
        fixture.triggers.stop()
        fixture.displaysChanged()

        #expect(fixture.count == 0)
    }

    @Test("starting again replaces what was watched: only the last handler is called")
    func startingAgain() {
        let fixture = Fixture()
        var first = 0
        fixture.triggers.start { first += 1 }
        fixture.start()

        fixture.displaysChanged()

        #expect(first == 0)
        #expect(fixture.count == 1)
    }
}
