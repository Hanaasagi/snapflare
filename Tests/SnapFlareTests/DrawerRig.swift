import AppKit

@testable import SnapFlare

/// A drawer controller wired to fakes, for the tests of the controller and of the views that sit
/// on it. The keys, the clock, the screen and the list of records are the test's to move.
@MainActor
final class DrawerRig {
    /// His 14-inch laptop: 1470 × 956 points, with the menu bar above 932.
    static let screen = DrawerScreen(
        frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
        visible: CGRect(x: 0, y: 0, width: 1470, height: 932))

    let recents = FakeRecents()
    let windowing = FakeWindowing()
    let peeking = FakePeeking()
    let backend = FakeSessionKeys()
    let scheduler = ManualScheduler()
    let workspace = NotificationCenter()
    let app = NotificationCenter()
    let distributed = NotificationCenter()
    let clicks = FakeClicks()
    var screen: DrawerScreen? = DrawerRig.screen
    var capturing = false
    var reduceMotion = false
    var now: TimeInterval = 1000
    var date = RecentFixtures.now
    var dismissed = 0
    var controller: DrawerController!
    var changes = 0

    init(count: Int, damaged: Set<Int> = []) {
        recents.records = DrawerFixtures.records(count, damaged: damaged)
        controller = DrawerController(
            recents: recents, windowing: windowing, peeking: peeking, keys: backend,
            scheduler: scheduler,
            triggers: DrawerTriggers.notifications(
                workspace: workspace, app: app, distributed: distributed,
                clicks: clicks.monitor, queue: nil),
            environment: DrawerEnvironment(
                screen: { [unowned self] in screen },
                triggerModifiers: { [.control, .option] },
                isCapturing: { [unowned self] in capturing },
                reduceMotion: { [unowned self] in reduceMotion },
                now: { [unowned self] in now },
                date: { [unowned self] in date },
                dismissOthers: { [unowned self] in dismissed += 1 }))
        controller.onChange = { [unowned self] in changes += 1 }
    }

    var ids: [String] { recents.records.map(\.id) }

    /// The frame of the drawer for `count` tiles on the screen of the tests.
    func frame(count: Int) -> CGRect {
        DrawerGeometry.frame(
            count: count, screen: DrawerRig.screen.frame,
            visible: DrawerRig.screen.visible)
    }
}
