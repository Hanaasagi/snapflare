import AppKit
import Testing

@testable import SnapFlare

/// What takes the place of the system's mouse monitors: the test clicks.
@MainActor
final class FakeClicks {
    private var handler: (@MainActor (CGPoint) -> Void)?
    private(set) var started = 0
    private(set) var stopped = 0

    var isWatching: Bool { handler != nil }

    var monitor: DrawerTriggers.ClickMonitor {
        { [self] onClick in
            started += 1
            handler = onClick
            return { [self] in
                stopped += 1
                handler = nil
            }
        }
    }

    /// A press of a mouse button, with the pointer at `point`.
    func click(at point: CGPoint) {
        handler?(point)
    }
}

/// What takes the drawer away on its own (F-013 "收起规则"): the notifications of the system and
/// the clicks outside, which are posted and made by hand here.
@MainActor
@Suite("DrawerTriggers")
struct DrawerTriggersTests {
    enum Event: CaseIterable, CustomTestStringConvertible, Sendable {
        case appActivated, spaceChanged, willSleep, screensSleep, displaysChanged, locked

        var testDescription: String { String(describing: self) }

        var reason: DrawerTriggers.Reason {
            switch self {
            case .appActivated: .appChanged
            case .spaceChanged: .spaceChanged
            case .willSleep, .screensSleep: .asleep
            case .displaysChanged: .displaysChanged
            case .locked: .screenLocked
            }
        }
    }

    private final class Rig {
        let workspace = NotificationCenter()
        let app = NotificationCenter()
        let distributed = NotificationCenter()
        let clicks = FakeClicks()
        var reasons: [DrawerTriggers.Reason] = []
        var inside: CGRect = CGRect(x: 100, y: 0, width: 800, height: 167)
        let triggers: DrawerTriggers

        @MainActor
        init() {
            triggers = DrawerTriggers.notifications(
                workspace: workspace, app: app, distributed: distributed,
                clicks: clicks.monitor, queue: nil)
        }

        @MainActor
        func start() {
            triggers.start(
                { [unowned self] in inside.contains($0) }, { [unowned self] in reasons.append($0) })
        }

        func post(_ event: Event) {
            switch event {
            case .appActivated:
                workspace.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
            case .spaceChanged:
                workspace.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
            case .willSleep:
                workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
            case .screensSleep:
                workspace.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
            case .displaysChanged:
                app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            case .locked:
                distributed.post(name: DrawerTriggers.screenLocked, object: nil)
            }
        }
    }

    @Test(
        "each of the system's notifications is a trigger, with its own reason",
        arguments: Event.allCases)
    func notificationTriggers(event: Event) {
        let rig = Rig()
        rig.start()

        rig.post(event)

        #expect(rig.reasons == [event.reason])
    }

    @Test("a click outside the drawer is a trigger, a click on it is not")
    func clicks() {
        let rig = Rig()
        rig.start()

        rig.clicks.click(at: CGPoint(x: 500, y: 80))
        #expect(rig.reasons.isEmpty)

        rig.clicks.click(at: CGPoint(x: 50, y: 80))
        rig.clicks.click(at: CGPoint(x: 500, y: 400))
        #expect(rig.reasons == [.clickedOutside, .clickedOutside])
    }

    @Test("nothing is watched before start")
    func nothingBeforeStart() {
        let rig = Rig()
        for event in Event.allCases { rig.post(event) }
        #expect(rig.reasons.isEmpty)
        #expect(!rig.clicks.isWatching)
        #expect(rig.clicks.started == 0)
    }

    @Test("after stop nothing triggers, and stopping twice is harmless")
    func stop() {
        let rig = Rig()
        rig.start()
        #expect(rig.clicks.isWatching)

        rig.triggers.stop()
        rig.triggers.stop()

        for event in Event.allCases { rig.post(event) }
        rig.clicks.click(at: CGPoint(x: 50, y: 80))
        #expect(rig.reasons.isEmpty)
        #expect(!rig.clicks.isWatching)
        #expect(rig.clicks.stopped == 1)
    }

    @Test("starting again replaces the watching instead of doubling it")
    func startAgain() {
        let rig = Rig()
        rig.start()
        rig.start()
        #expect(rig.clicks.started == 2)
        #expect(rig.clicks.stopped == 1)

        rig.post(.spaceChanged)
        rig.clicks.click(at: CGPoint(x: 50, y: 80))

        #expect(rig.reasons == [.spaceChanged, .clickedOutside])
    }

    @Test("the lock notification is the one the system posts to other processes")
    func lockName() {
        #expect(DrawerTriggers.screenLocked.rawValue == "com.apple.screenIsLocked")
    }
}
