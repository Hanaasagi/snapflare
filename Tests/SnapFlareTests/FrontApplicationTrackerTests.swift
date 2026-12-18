import AppKit
import Testing

@testable import SnapFlare

/// What SnapFlare remembers of the application the user came from (F-015): the last regular
/// application other than itself that came to the front.
@MainActor
@Suite("FrontApplicationTracker")
struct FrontApplicationTrackerTests {
    private let ownPID: pid_t = 900

    /// A tracker on a private notification center, handled where the notification is posted, so
    /// that a test can post one and look at the result at once. The system's center is never
    /// involved.
    @MainActor
    private final class Fixture {
        let workspace = NotificationCenter()
        let tracker: FrontApplicationTracker

        init(
            ownPID: pid_t, regular: @escaping @MainActor (pid_t) -> Bool = { _ in true },
            front: pid_t? = nil
        ) {
            tracker = FrontApplicationTracker(
                workspace: workspace, ownPID: ownPID, queue: nil,
                activatedPID: { $0.userInfo?["pid"] as? pid_t }, isRegular: regular,
                frontPID: { front })
        }

        func activate(_ pid: pid_t?) {
            workspace.post(
                name: NSWorkspace.didActivateApplicationNotification, object: nil,
                userInfo: pid.map { ["pid": $0] })
        }
    }

    @Test("nothing is remembered before an application comes to the front")
    func startsEmpty() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()

        #expect(fixture.tracker.lastOtherPID == nil)
    }

    @Test("the application that is in front when it starts is remembered: none announces it")
    func remembersTheApplicationInFront() {
        let fixture = Fixture(ownPID: ownPID, front: 500)

        fixture.tracker.start()

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("SnapFlare in front, or a helper, or no application, is not remembered at the start")
    func remembersNoOneAtTheStart() {
        let itself = Fixture(ownPID: ownPID, front: ownPID)
        let helper = Fixture(ownPID: ownPID, regular: { $0 != 600 }, front: 600)
        let none = Fixture(ownPID: ownPID, front: nil)

        itself.tracker.start()
        helper.tracker.start()
        none.tracker.start()

        #expect(itself.tracker.lastOtherPID == nil)
        #expect(helper.tracker.lastOtherPID == nil)
        #expect(none.tracker.lastOtherPID == nil)
    }

    @Test("an application that comes to the front after the start replaces the one in front then")
    func theNewestWinsOverTheOneAtTheStart() {
        let fixture = Fixture(ownPID: ownPID, front: 500)
        fixture.tracker.start()

        fixture.activate(501)

        #expect(fixture.tracker.lastOtherPID == 501)
    }

    @Test("the application that comes to the front is remembered")
    func remembersTheApplication() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()

        fixture.activate(500)

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("the newest one is remembered")
    func remembersTheNewest() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()

        fixture.activate(500)
        fixture.activate(501)

        #expect(fixture.tracker.lastOtherPID == 501)
    }

    @Test("SnapFlare coming to the front does not replace the one it came from")
    func ignoresItself() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()

        fixture.activate(500)
        fixture.activate(ownPID)

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("an application that is not a regular one does not count: Spotlight comes on the way")
    func ignoresHelpers() {
        let fixture = Fixture(ownPID: ownPID, regular: { $0 != 600 })
        fixture.tracker.start()

        fixture.activate(500)
        fixture.activate(600)

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("a notification that does not say which application is ignored")
    func ignoresNotificationsWithoutAnApplication() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()
        fixture.activate(500)

        fixture.activate(nil)

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("nothing is noticed before it starts, or after it stops; what was seen stays")
    func startAndStop() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.activate(400)
        #expect(fixture.tracker.lastOtherPID == nil)

        fixture.tracker.start()
        fixture.activate(500)
        fixture.tracker.stop()
        fixture.activate(501)

        #expect(fixture.tracker.lastOtherPID == 500)
    }

    @Test("starting twice is one watch, not two, and it can start again after a stop")
    func startTwice() {
        let fixture = Fixture(ownPID: ownPID)
        fixture.tracker.start()
        fixture.tracker.start()
        fixture.tracker.stop()
        fixture.activate(500)
        #expect(fixture.tracker.lastOtherPID == nil)

        fixture.tracker.start()
        fixture.activate(501)

        #expect(fixture.tracker.lastOtherPID == 501)
    }
}
