import AppKit
import Combine
import Testing

@testable import SnapFlare

/// A list of recent screenshots for the drawer to use: it writes down what the drawer asks of it,
/// and its records and its check change when the test says so.
@MainActor
final class FakeRecents: DrawerRecents {
    var records: [RecentRecord] = [] {
        didSet { for handler in recordsHandlers { handler(records) } }
    }
    var copiedID: String? {
        didSet { for handler in copiedHandlers { handler(copiedID) } }
    }

    /// What the drawer asked for, in order: "prune", "copy <id>", "edit <id>", "delete <id>",
    /// "pin <id>", "drag <id>", "original <id>".
    private(set) var calls: [String] = []
    /// Whether a copy succeeds at once.
    var copySucceeds = false
    /// Where the picture of each tile that was pinned was on the screen, in order.
    private(set) var pinnedFrom: [CGRect] = []
    /// The promise that was last handed out for a drag.
    private(set) var lastPromise: ScreenshotFilePromise?
    /// How long records are kept.
    var retention = RecentRetention.standard
    /// The original of each record that has one to show; for any other `original(of:)` is nil.
    var originals: [String: CGImage] = [:]
    /// Whether an original is kept waiting until the test hands it over (`deliverOriginals`).
    var holdsOriginals = false

    private var recordsHandlers: [@MainActor ([RecentRecord]) -> Void] = []
    private var copiedHandlers: [@MainActor (String?) -> Void] = []
    private var waiting: [(id: String, continuation: CheckedContinuation<CGImage?, Never>)] = []

    func prune() async { calls.append("prune") }

    /// Writes "original <id>" down, and answers at once, or when the test says.
    func original(of id: String) async -> CGImage? {
        calls.append("original \(id)")
        guard holdsOriginals else { return originals[id] }
        return await withCheckedContinuation { waiting.append((id, $0)) }
    }

    /// Waits until `count` originals have been asked for and are held, which takes the tasks that
    /// ask a turn on the main actor, then hands them over, the oldest request first.
    func deliverOriginals(asked count: Int) async {
        var turns = 0
        while waiting.count < count, turns < 1000 {
            await Task.yield()
            turns += 1
        }
        let delivered = waiting
        waiting = []
        for request in delivered { request.continuation.resume(returning: originals[request.id]) }
    }

    func copy(_ id: String) {
        calls.append("copy \(id)")
        if copySucceeds { copiedID = id }
    }

    func edit(_ id: String) { calls.append("edit \(id)") }

    func pin(_ id: String, from tile: CGRect) {
        calls.append("pin \(id)")
        pinnedFrom.append(tile)
    }

    /// A promise for a record that can be dragged, and nothing for one that is damaged or gone.
    func dragPromise(for id: String) -> ScreenshotFilePromise? {
        calls.append("drag \(id)")
        guard let record = records.first(where: { $0.id == id }), !record.isDamaged else {
            return nil
        }
        let promise = ScreenshotFilePromise(
            png: EncodedPNG { Data("png".utf8) }, capturedAt: record.capturedAt,
            template: "Screenshot %1$@ at %2$@", folder: .unused(), onFailure: { _ in })
        lastPromise = promise
        return promise
    }

    /// The record stays in the list, as it does for the moments the real one takes to go: the test
    /// takes it out with `finishDeleting`.
    func delete(_ id: String) { calls.append("delete \(id)") }

    func finishDeleting(_ id: String) { records.removeAll { $0.id == id } }

    func observeRecords(
        _ handler: @escaping @MainActor ([RecentRecord]) -> Void
    ) -> AnyCancellable {
        recordsHandlers.append(handler)
        return AnyCancellable {}
    }

    func observeCopied(_ handler: @escaping @MainActor (String?) -> Void) -> AnyCancellable {
        copiedHandlers.append(handler)
        return AnyCancellable {}
    }
}

/// A panel that only writes down what it was asked to do.
@MainActor
final class FakeWindowing: DrawerWindowing {
    enum Call: Equatable {
        case rise(CGRect)
        case resize(CGRect)
        case stepAside
        case fall
    }

    private(set) var calls: [Call] = []

    func rise(to frame: CGRect) { calls.append(.rise(frame)) }
    func resize(to frame: CGRect) { calls.append(.resize(frame)) }
    func stepAside() { calls.append(.stepAside) }
    func fall() { calls.append(.fall) }
}

/// The logic of the drawer: what opens it and closes it, what the keys, the wheel, the pointer and
/// the clicks do, and what a tile asks of the records (F-013).
@MainActor
@Suite("DrawerController")
struct DrawerControllerTests {
    private let control: HotKeyBinding.Modifiers = [.control, .option]
    private let left = HotKeyBinding(keyCode: DrawerKeys.leftArrow, modifiers: [])
    private let right = HotKeyBinding(keyCode: DrawerKeys.rightArrow, modifiers: [])
    private let returnKey = HotKeyBinding(keyCode: DrawerKeys.returnKey, modifiers: [])
    private let escape = HotKeyBinding(keyCode: DrawerKeys.escape, modifiers: [])
    private let deleteKey = HotKeyBinding(keyCode: DrawerKeys.delete, modifiers: [])
    private let editKey = HotKeyBinding(keyCode: DrawerKeys.letterE, modifiers: [])
    private let lastKey = HotKeyBinding(keyCode: DrawerKeys.rightArrow, modifiers: [.command])
    private let pinKey = HotKeyBinding(keyCode: DrawerKeys.letterP, modifiers: [])

    // MARK: - Opening and closing

    @Test("the shortcut opens the drawer: first tile selected, panel up, keys and watching on")
    func summon() async {
        let rig = DrawerRig(count: 12)

        rig.controller.toggle()

        #expect(rig.controller.isOpen)
        #expect(rig.controller.selected == 0)
        #expect(rig.controller.offset == 0)
        #expect(rig.controller.records.count == 12)
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 12))])
        #expect(
            rig.backend.registered.count == DrawerKeys.table(trigger: [.control, .option]).count)
        #expect(rig.clicks.isWatching)
        #expect(rig.dismissed == 1)
        await rig.controller.pruning?.value
        #expect(rig.recents.calls == ["prune"])
    }

    @Test("the shortcut again closes it, and the keys and the watching end with it")
    func toggleCloses() {
        let rig = DrawerRig(count: 3)
        rig.controller.toggle()

        rig.controller.toggle()

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.backend.registered.isEmpty)
        #expect(!rig.clicks.isWatching)
    }

    @Test("a shortcut while the drawer goes down opens it again, from the first tile")
    func summonWhileFalling() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(lastKey)
        #expect(rig.controller.selected == 11)
        rig.controller.toggle()

        rig.controller.toggle()

        #expect(rig.controller.isOpen)
        #expect(rig.controller.selected == 0)
        #expect(rig.controller.offset == 0)
        #expect(rig.windowing.calls.map(\.isRise) == [true, false, true])
        #expect(rig.backend.registered.count == DrawerKeys.table(trigger: control).count)
    }

    @Test("closing a drawer that is closed does nothing")
    func collapseWhenClosed() {
        let rig = DrawerRig(count: 3)
        rig.controller.collapse(.failure)
        #expect(rig.windowing.calls.isEmpty)
    }

    @Test("a capture that is under way keeps the drawer shut")
    func capturingKeepsItShut() {
        let rig = DrawerRig(count: 3)
        rig.capturing = true

        rig.controller.toggle()

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.isEmpty)
        #expect(rig.backend.registered.isEmpty)
        #expect(rig.dismissed == 0)
    }

    @Test("without a screen there is nowhere to open")
    func noScreen() {
        let rig = DrawerRig(count: 3)
        rig.screen = nil

        rig.controller.toggle()

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.isEmpty)
    }

    @Test("the drawer does not list the screenshots that have expired")
    func summonFiltersTheExpired() {
        let rig = DrawerRig(count: 12)
        // The records were taken 0 to 11 seconds after the moment: the first six are a week old.
        rig.date = RecentFixtures.moment + RecentRetention.standard.maxAge + 5.5

        rig.controller.toggle()

        #expect(rig.controller.records.map(\.id) == Array(rig.ids.prefix(6)))
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 6))])
    }

    @Test("the days of the setting decide what has expired, as they stand when the drawer opens")
    func summonFiltersByTheDaysOfTheSetting() {
        let rig = DrawerRig(count: 3)
        // The records are three days old, and a little more.
        rig.date = RecentFixtures.moment + 3 * 86400 + 10
        rig.recents.retention = .keeping(days: 2)

        rig.controller.toggle()
        #expect(rig.controller.isEmpty)

        rig.controller.collapse()
        rig.recents.retention = .keeping(days: 5)
        rig.controller.toggle()
        #expect(rig.controller.records.map(\.id) == rig.ids)
    }

    @Test("when every screenshot has expired the drawer is the empty card")
    func summonWithNothingLeft() {
        let rig = DrawerRig(count: 3)
        rig.date = RecentFixtures.moment + 8 * 24 * 60 * 60

        rig.controller.toggle()

        #expect(rig.controller.isOpen)
        #expect(rig.controller.isEmpty)
        #expect(rig.controller.selected == nil)
        #expect(rig.controller.frame.size == DrawerGeometry.emptySize)
    }

    // MARK: - Keys

    @Test("the arrow keys move the selection, and bring the tile into view")
    func arrowKeys() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(right)
        #expect(rig.controller.selected == 1)
        // Tile 1 is in view already.
        #expect(rig.controller.offset == 0)
        #expect(!rig.controller.isAnimating)

        rig.backend.press(lastKey)
        #expect(rig.controller.selected == 11)
        // The row glides to its end, 1004 points on this screen.
        #expect(rig.controller.isAnimating)
        rig.now += 0.3
        rig.controller.tick()
        #expect(rig.controller.offset == 1004)
        #expect(!rig.controller.isAnimating)
    }

    @Test("with reduced motion the row jumps, and the ends do not nudge")
    func reducedMotion() {
        let rig = DrawerRig(count: 12)
        rig.reduceMotion = true
        rig.controller.toggle()

        rig.backend.press(lastKey)
        #expect(rig.controller.offset == 1004)
        #expect(!rig.controller.isAnimating)

        rig.backend.press(right)
        #expect(rig.controller.selected == 11)
        #expect(!rig.controller.isAnimating)
    }

    @Test("a key at the end of the row nudges it, and does not go around")
    func nudgeAtTheEnd() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(left)

        #expect(rig.controller.selected == 0)
        #expect(rig.controller.isAnimating)
        rig.now += DrawerScroller.bumpDuration / 2
        #expect(abs(rig.controller.nudgeShift() - DrawerScroller.bumpDistance) < 0.01)
        rig.now += 1
        rig.controller.tick()
        #expect(!rig.controller.isAnimating)
        #expect(rig.controller.nudgeShift() == 0)
    }

    @Test("every change that the user can see is announced")
    func announcesChanges() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        let before = rig.changes

        rig.backend.press(right)

        #expect(rig.changes > before)
    }

    @Test("Esc closes the drawer")
    func escapeCloses() {
        let rig = DrawerRig(count: 3)
        rig.controller.toggle()

        rig.backend.press(escape)

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
    }

    @Test("the keys of the drawer do nothing once it is closed")
    func keysAfterClose() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.collapse(.hotKey)

        rig.controller.press(.next)

        #expect(rig.controller.selected == 0)
    }

    // MARK: - Copying

    @Test("Return copies the tile, ends the keys at once, and waits for the check")
    func copyKey() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(returnKey)

        #expect(rig.recents.calls == ["copy \(rig.ids[0])"])
        #expect(rig.controller.copying == rig.ids[0])
        #expect(rig.controller.checked == nil)
        #expect(rig.controller.isOpen)
        #expect(rig.backend.registered.isEmpty)
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 12))])
    }

    @Test("when the copy has succeeded the check shows, and the drawer goes down after it")
    func copyShowsTheCheck() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(returnKey)

        rig.recents.copiedID = rig.ids[0]
        #expect(rig.controller.checked == rig.ids[0])

        rig.scheduler.advance(by: DrawerController.checkDuration - 0.01)
        #expect(rig.controller.isOpen)
        rig.scheduler.advance(by: 0.02)
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.controller.checked == nil)
    }

    @Test("the check shows for four tenths of a second, and a copy may take two seconds")
    func timings() {
        #expect(DrawerController.checkDuration == 0.4)
        #expect(DrawerController.copyTimeout == 2)
    }

    @Test("a copy that never finishes does not keep the drawer up")
    func copyTimesOut() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(returnKey)

        rig.scheduler.advance(by: DrawerController.copyTimeout - 0.01)
        #expect(rig.controller.isOpen)
        rig.scheduler.advance(by: 0.02)

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("a copy that fails and closes the drawer on its own leaves nothing waiting")
    func copyFailureCollapses() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(returnKey)

        rig.controller.collapse(.failure)

        #expect(!rig.controller.isOpen)
        #expect(rig.controller.copying == nil)
        #expect(rig.scheduler.pending == 0)
    }

    @Test("while a copy is under way the drawer takes no more input")
    func inputIsIgnoredWhileCopying() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(returnKey)

        rig.controller.press(.next)
        rig.controller.wheel(by: 100)
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 200, y: 80), over: 1)
        rig.controller.click(on: 2, target: .delete)

        #expect(rig.controller.selected == 0)
        #expect(rig.controller.offset == 0)
        #expect(rig.controller.records.count == 12)
        #expect(rig.recents.calls == ["copy \(rig.ids[0])"])
    }

    @Test("a check for a tile that is not being copied is not shown")
    func strayCheck() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.recents.copiedID = rig.ids[3]

        #expect(rig.controller.checked == nil)
        #expect(rig.controller.isOpen)
    }

    @Test("a damaged tile cannot be copied, nor edited")
    func damagedTile() {
        let rig = DrawerRig(count: 3, damaged: [0])
        rig.controller.toggle()

        rig.backend.press(returnKey)
        rig.backend.press(editKey)

        #expect(rig.recents.calls.isEmpty)
        #expect(rig.controller.isOpen)
        #expect(rig.controller.copying == nil)
    }

    // MARK: - Editing

    @Test("E sends the tile to the editor and the drawer goes down at once")
    func editKeyOpensTheEditor() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(editKey)

        #expect(rig.recents.calls == ["edit \(rig.ids[0])"])
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.backend.registered.isEmpty)
    }

    // MARK: - Pinning

    @Test("P pins the tile from where its picture is, and the drawer goes down at once")
    func pinKeyPins() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(pinKey)

        #expect(rig.recents.calls == ["pin \(rig.ids[0])"])
        // The drawer is 1280 wide, in the middle of the screen and 16 above its bottom: the
        // picture of the first tile is 20 in from the left and 39 up from the bottom.
        #expect(rig.recents.pinnedFrom == [CGRect(x: 115, y: 55, width: 176, height: 112)])
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.backend.registered.isEmpty)
    }

    @Test("P pins as well while the modifiers of the shortcut are still held")
    func pinKeyWithTheTrigger() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.letterP, modifiers: control))

        #expect(rig.recents.calls == ["pin \(rig.ids[0])"])
        #expect(!rig.controller.isOpen)
    }

    @Test("a click on the pin button pins that tile, from where its picture is in the scrolled row")
    func clickPins() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.wheel(by: 400)

        rig.controller.click(on: 4, target: .pin)

        #expect(rig.recents.calls == ["pin \(rig.ids[4])"])
        // The fifth tile starts 772 into the row, which is scrolled by 400, in a drawer whose
        // left edge is at 95.
        #expect(rig.recents.pinnedFrom == [CGRect(x: 467, y: 55, width: 176, height: 112)])
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
    }

    @Test("a pin while the row is nudged starts from where the picture is drawn, as a drag does")
    func pinDuringANudge() throws {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(left)
        rig.now += DrawerScroller.bumpDuration / 2
        let shift = rig.controller.nudgeShift()
        #expect(abs(shift - DrawerScroller.bumpDistance) < 0.01)

        rig.backend.press(pinKey)

        // At rest the picture of the first tile is at 115, 55 (see `pinKeyPins`).
        let from = try #require(rig.recents.pinnedFrom.first)
        #expect(abs(from.minX - (115 + shift)) < 0.01)
        #expect(from.minY == 55)
        #expect(from.size == CGSize(width: 176, height: 112))
    }

    @Test("a damaged tile cannot be pinned")
    func damagedTileIsNotPinned() {
        let rig = DrawerRig(count: 3, damaged: [0])
        rig.controller.toggle()

        rig.backend.press(pinKey)
        rig.controller.click(on: 0, target: .pin)

        #expect(rig.recents.calls.isEmpty)
        #expect(rig.controller.isOpen)
    }

    @Test("while a copy is under way a click on the pin button does nothing")
    func pinWhileCopying() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(returnKey)

        rig.controller.click(on: 2, target: .pin)
        rig.controller.press(.pin)

        #expect(rig.recents.calls == ["copy \(rig.ids[0])"])
        #expect(rig.recents.pinnedFrom.isEmpty)
    }

    // MARK: - Deleting

    @Test("Delete takes the tile out, selects the next older one, and keeps the drawer open")
    func deleteKeyDeletes() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(right)
        let ids = rig.ids

        rig.backend.press(deleteKey)

        #expect(rig.recents.calls == ["delete \(ids[1])"])
        #expect(rig.controller.isOpen)
        #expect(rig.controller.records.map(\.id) == ids.filter { $0 != ids[1] })
        #expect(rig.controller.selected == 1)
        #expect(rig.controller.selectedID == ids[2])
        #expect(rig.windowing.calls.last == .resize(rig.frame(count: 11)))
    }

    @Test("a record that is being deleted does not come back when the list changes meanwhile")
    func deletedRecordStaysOut() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        let ids = rig.ids
        rig.backend.press(deleteKey)
        #expect(rig.controller.records.count == 11)

        // The list publishes again with the record still in it, as when another record is added.
        rig.recents.records = rig.recents.records
        #expect(rig.controller.records.map(\.id) == Array(ids.dropFirst()))

        // And once the list has let go of it, there is nothing left to keep out.
        rig.recents.finishDeleting(ids[0])
        #expect(rig.controller.records.map(\.id) == Array(ids.dropFirst()))
    }

    @Test("a record whose deletion failed is in the drawer again when it opens the next time")
    func failedDeleteComesBack() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        let ids = rig.ids
        // The list keeps the record, as it does when its folder cannot be removed.
        rig.backend.press(deleteKey)
        #expect(rig.controller.records.count == 11)

        rig.controller.collapse()
        rig.controller.toggle()
        #expect(rig.controller.records.map(\.id) == ids)

        // A deletion that is only slow goes through after all, and the tile goes with it.
        rig.recents.finishDeleting(ids[0])
        #expect(rig.controller.records.map(\.id) == Array(ids.dropFirst()))
    }

    @Test("deleting shortens the row, and the scroll position goes with it")
    func deleteClampsTheScroll() {
        let rig = DrawerRig(count: 12)
        rig.reduceMotion = true
        rig.controller.toggle()
        rig.backend.press(lastKey)
        #expect(rig.controller.offset == 1004)

        rig.backend.press(deleteKey)

        // Eleven tiles are 816 points shorter than the window is wide, and the selection is
        // the one before the one that went.
        #expect(rig.controller.selected == 10)
        #expect(rig.controller.offset <= 816)
        #expect(
            rig.controller.offset
                == DrawerGeometry.revealOffset(
                    for: 10, current: 816, count: 11, viewport: rig.frame(count: 11).width))
    }

    @Test("when the tiles all fit after a delete the drawer is narrower, and centered again")
    func deleteNarrowsTheDrawer() {
        let rig = DrawerRig(count: 7)
        rig.controller.toggle()
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 7))])

        rig.backend.press(deleteKey)

        let narrower = rig.frame(count: 6)
        #expect(narrower.width < rig.frame(count: 7).width)
        #expect(narrower.midX == DrawerRig.screen.frame.midX)
        #expect(rig.windowing.calls.last == .resize(narrower))
    }

    @Test("deleting the last tile leaves the empty card")
    func deleteTheLast() {
        let rig = DrawerRig(count: 1)
        rig.controller.toggle()

        rig.backend.press(deleteKey)

        #expect(rig.controller.isEmpty)
        #expect(rig.controller.selected == nil)
        #expect(rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .resize(rig.frame(count: 0)))
        #expect(rig.controller.frame.size == DrawerGeometry.emptySize)
    }

    // MARK: - The list changed

    @Test("a screenshot that arrives while the drawer is open goes first, and the selection stays")
    func newRecordArrives() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(right)
        let selected = rig.controller.records[1].id

        rig.recents.records.insert(DrawerFixtures.record(secondsAfter: 100), at: 0)

        #expect(rig.controller.records.count == 13)
        #expect(rig.controller.records[rig.controller.selected ?? 0].id == selected)
        #expect(rig.windowing.calls.last == .resize(rig.frame(count: 13)))
    }

    @Test("records that change while the drawer is closed are read when it opens")
    func listChangesWhileClosed() {
        let rig = DrawerRig(count: 3)
        rig.recents.records.insert(DrawerFixtures.record(secondsAfter: 100), at: 0)
        #expect(rig.windowing.calls.isEmpty)

        rig.controller.toggle()

        #expect(rig.controller.records.count == 4)
    }

    // MARK: - The wheel and the pointer

    @Test("the wheel scrolls and leaves the selection where it is")
    func wheelScrolls() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.controller.wheel(by: 300)

        #expect(rig.controller.offset == 300)
        #expect(rig.controller.selected == 0)
    }

    @Test("the wheel cannot scroll past either end")
    func wheelStopsAtTheEnds() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.controller.wheel(by: -50)
        #expect(rig.controller.offset == 0)
        rig.controller.wheel(by: 5000)
        #expect(rig.controller.offset == 1004)
    }

    @Test("the first key after the wheel only brings the selection back into view")
    func pullBack() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.wheel(by: 300)

        rig.backend.press(right)

        // Tiles 0 and 1 are partly out of view at 300 points; tile 2 is the nearest whole one.
        #expect(rig.controller.selected == 2)
        #expect(rig.controller.offset == 300)

        rig.backend.press(right)
        #expect(rig.controller.selected == 3)
    }

    @Test("the pointer takes the selection only after it has travelled a few points")
    func pointerTakesOver() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.controller.pointerMoved(to: CGPoint(x: 400, y: 80), over: 1)
        #expect(rig.controller.selected == 0)

        rig.controller.pointerMoved(to: CGPoint(x: 402, y: 80), over: 1)
        #expect(rig.controller.selected == 0)
        #expect(rig.controller.owner == .keyboard)

        rig.controller.pointerMoved(to: CGPoint(x: 406, y: 80), over: 1)
        #expect(rig.controller.selected == 1)
        #expect(rig.controller.owner == .mouse)
    }

    @Test(
        "the buttons show on the selected tile under the pointer, when the mouse has the selection")
    func buttons() {
        let rig = DrawerRig(count: 12, damaged: [1])
        rig.controller.toggle()
        #expect(rig.controller.buttons(for: 0) == .none)

        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        #expect(rig.controller.owner == .mouse)
        #expect(rig.controller.buttons(for: 0) == .copyPinAndDelete)
        #expect(rig.controller.buttons(for: 1) == .none)

        rig.controller.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        #expect(rig.controller.buttons(for: 1) == .deleteOnly)
        #expect(rig.controller.buttons(for: 0) == .none)

        // A key gives the selection back to the keyboard, and the buttons go.
        rig.backend.press(left)
        #expect(rig.controller.buttons(for: 0) == .none)
    }

    @Test("a key that moves nothing, at the end of the row, still takes the buttons away")
    func keyTakesTheButtonsAway() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        #expect(rig.controller.buttons(for: 0) == .copyPinAndDelete)

        rig.backend.press(left)

        #expect(rig.controller.selected == 0)
        #expect(rig.controller.owner == .keyboard)
        #expect(rig.controller.buttons(for: 0) == .none)
    }

    @Test("closing forgets the tile that was under the pointer")
    func closeForgetsTheHoveredTile() {
        let rig = DrawerRig(count: 3)
        rig.controller.toggle()
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        #expect(rig.controller.hovered == 0)

        rig.controller.toggle()

        #expect(rig.controller.hovered == nil)
    }

    @Test(
        "the pointer leaving the drawer, or the row scrolling under it, changes the tile under it")
    func hoverChanges() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        #expect(rig.controller.buttons(for: 0) == .copyPinAndDelete)

        rig.controller.hoverChanged(to: nil)

        #expect(rig.controller.hovered == nil)
        #expect(rig.controller.buttons(for: 0) == .none)
        #expect(rig.controller.selected == 0)
    }

    // MARK: - Clicks

    @Test("a click on a tile sends it to the editor")
    func clickEdits() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.controller.click(on: 2, target: .body)

        #expect(rig.recents.calls == ["edit \(rig.ids[2])"])
        #expect(!rig.controller.isOpen)
    }

    @Test("a click on the copy button copies that tile")
    func clickCopies() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        rig.controller.click(on: 1, target: .copy)

        #expect(rig.recents.calls == ["copy \(rig.ids[1])"])
        #expect(rig.controller.copying == rig.ids[1])
    }

    @Test("a click on the delete button deletes that tile and does not scroll the row")
    func clickDeletes() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.wheel(by: 400)
        let ids = rig.ids

        rig.controller.click(on: 4, target: .delete)

        #expect(rig.recents.calls == ["delete \(ids[4])"])
        #expect(rig.controller.records.count == 11)
        #expect(rig.controller.offset == 400)
        #expect(rig.controller.isOpen)
    }

    @Test("a damaged tile only lets itself be deleted")
    func clickDamaged() {
        let rig = DrawerRig(count: 3, damaged: [1])
        rig.controller.toggle()

        rig.controller.click(on: 1, target: .body)
        rig.controller.click(on: 1, target: .copy)
        #expect(rig.recents.calls.isEmpty)

        rig.controller.click(on: 1, target: .delete)
        #expect(rig.recents.calls == ["delete \(rig.ids[1])"])
    }

    // MARK: - Dragging out

    /// The point on the screen of the tests that is outside the drawer, above it.
    private func outside(_ rig: DrawerRig) -> CGPoint {
        CGPoint(x: rig.controller.frame.midX, y: rig.controller.frame.maxY + 100)
    }

    @Test("a drag out of a tile is given the promise of that tile's file")
    func dragPromiseForATile() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        let promise = rig.controller.dragPromise(forTile: 2)

        #expect(promise != nil)
        #expect(promise === rig.recents.lastPromise)
        #expect(rig.recents.calls == ["drag \(rig.ids[2])"])
    }

    @Test("a damaged tile, a tile that is not there and a closed drawer have nothing to drag")
    func nothingToDrag() {
        let rig = DrawerRig(count: 3, damaged: [1])
        #expect(rig.controller.dragPromise(forTile: 0) == nil)
        rig.controller.toggle()

        #expect(rig.controller.dragPromise(forTile: 1) == nil)
        #expect(rig.controller.dragPromise(forTile: 7) == nil)
        #expect(rig.controller.dragPromise(forTile: -1) == nil)
        #expect(rig.recents.calls.isEmpty)

        // A drawer that was open and is closed again still knows its records, and gives no
        // promise for them.
        rig.controller.toggle()
        #expect(rig.controller.dragPromise(forTile: 0) == nil)
        #expect(rig.recents.calls.isEmpty)
    }

    @Test("while a copy is under way, or a drag, there is nothing more to drag")
    func nothingToDragNow() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()
        #expect(rig.controller.dragPromise(forTile: 0) == nil)

        let copying = DrawerRig(count: 12)
        copying.controller.toggle()
        copying.backend.press(returnKey)
        #expect(copying.controller.dragPromise(forTile: 1) == nil)
    }

    @Test("a drag that begins gets the drawer out of the way: no keys, no watching, a window aside")
    func dragBegins() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        #expect(rig.controller.buttons(for: 0) == .copyPinAndDelete)
        let before = rig.changes

        rig.controller.dragBegan()

        #expect(rig.controller.isDragging)
        #expect(rig.controller.isOpen)
        #expect(rig.backend.registered.isEmpty)
        #expect(!rig.clicks.isWatching)
        #expect(rig.controller.hovered == nil)
        #expect(rig.controller.buttons(for: 0) == .none)
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 12)), .stepAside])
        #expect(rig.changes > before)
    }

    @Test("a drag that begins on a closed drawer, or on one that is being dragged from, is ignored")
    func dragBeginsOnlyOnce() {
        let closed = DrawerRig(count: 12)
        closed.controller.dragBegan()
        #expect(!closed.controller.isDragging)
        #expect(closed.windowing.calls.isEmpty)

        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()
        rig.controller.dragBegan()
        #expect(rig.windowing.calls.filter { $0 == .stepAside }.count == 1)
    }

    @Test("a drop that is taken closes the drawer, and the window goes down")
    func dragAccepted() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()

        rig.controller.dragEnded(accepted: true)

        #expect(!rig.controller.isOpen)
        #expect(!rig.controller.isDragging)
        #expect(rig.windowing.calls == [.rise(rig.frame(count: 12)), .stepAside, .fall])
        #expect(rig.backend.registered.isEmpty)
        #expect(!rig.clicks.isWatching)
    }

    @Test("a drop that is not taken brings the drawer back as it was, with its keys and watching")
    func dragNotAccepted() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(right)
        rig.controller.wheel(by: 100)
        rig.controller.dragBegan()

        rig.controller.dragEnded(accepted: false)

        let frame = rig.frame(count: 12)
        #expect(rig.controller.isOpen)
        #expect(!rig.controller.isDragging)
        #expect(rig.windowing.calls == [.rise(frame), .stepAside, .rise(frame)])
        #expect(rig.backend.registered.count == DrawerKeys.table(trigger: control).count)
        #expect(rig.clicks.isWatching)
        #expect(rig.controller.selected == 1)
        #expect(rig.controller.offset == 100)
        #expect(rig.controller.records.count == 12)
        // The pointer has to move again before a tile has its buttons back.
        #expect(rig.controller.hovered == nil)
        // And the keys work.
        rig.backend.press(right)
        #expect(rig.controller.selected == 2)
    }

    @Test("a click outside while something is dragged out of the drawer does not close it")
    func clickOutsideDuringTheDrag() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()

        rig.clicks.click(at: outside(rig))

        #expect(rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .stepAside)
    }

    @Test("while a drag is under way the drawer takes no input")
    func inputIsIgnoredWhileDragging() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()

        rig.controller.press(.next)
        rig.controller.wheel(by: 100)
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 200, y: 80), over: 1)
        rig.controller.hoverChanged(to: 1)
        rig.controller.click(on: 2, target: .delete)
        rig.controller.click(on: 2, target: .pin)

        #expect(rig.controller.selected == 0)
        #expect(rig.controller.offset == 0)
        #expect(rig.controller.hovered == nil)
        #expect(rig.controller.records.count == 12)
        #expect(rig.recents.calls.isEmpty)
    }

    @Test(
        "when something else closes the drawer during a drag, its window waits for the drag to end",
        arguments: [
            DrawerController.CollapseReason.hotKey, .captureStarted, .failure,
            .trigger(.appChanged),
        ], [false, true])
    func collapseDuringTheDrag(reason: DrawerController.CollapseReason, accepted: Bool) {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()

        rig.controller.collapse(reason)

        #expect(!rig.controller.isOpen)
        #expect(!rig.windowing.calls.contains(.fall))

        // Taken by something or not, the end of the drag is what lets the window go.
        rig.controller.dragEnded(accepted: accepted)
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
        #expect(rig.windowing.calls.filter { $0 == .fall }.count == 1)
        #expect(rig.windowing.calls.filter(\.isRise).count == 1)
        #expect(rig.backend.registered.isEmpty)
    }

    @Test("the shortcut twice during a drag opens the drawer anew; the old end is ignored")
    func summonDuringTheDrag() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.controller.dragBegan()
        rig.controller.toggle()
        rig.controller.toggle()
        #expect(rig.controller.isOpen)
        #expect(!rig.controller.isDragging)
        #expect(rig.windowing.calls.last?.isRise == true)
        let calls = rig.windowing.calls

        rig.controller.dragEnded(accepted: true)

        #expect(rig.controller.isOpen)
        #expect(rig.windowing.calls == calls)
        #expect(rig.backend.registered.count == DrawerKeys.table(trigger: control).count)
    }

    @Test("an end that no drag began does nothing")
    func strayDragEnd() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        let calls = rig.windowing.calls

        rig.controller.dragEnded(accepted: true)
        rig.controller.dragEnded(accepted: false)

        #expect(rig.controller.isOpen)
        #expect(rig.windowing.calls == calls)
    }

    // MARK: - What closes it

    @Test("a click outside the drawer closes it, a click on it does not")
    func outsideClick() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        let frame = rig.controller.frame

        rig.clicks.click(at: CGPoint(x: frame.midX, y: frame.midY))
        #expect(rig.controller.isOpen)

        rig.clicks.click(at: CGPoint(x: frame.midX, y: frame.maxY + 100))
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
    }

    @Test(
        "another app, another space, the displays, the lock and sleep close it",
        arguments: [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSApplication.didChangeScreenParametersNotification,
            DrawerTriggers.screenLocked,
        ])
    func notifications(name: Notification.Name) {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()

        for center in [rig.workspace, rig.app, rig.distributed] {
            center.post(name: name, object: nil)
        }

        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.filter { $0 == .fall }.count == 1)
        #expect(rig.backend.registered.isEmpty)
    }

    // MARK: - Time

    @Test("a frame of the animation moves the row to the time it is drawn at")
    func tickMovesTheRow() {
        let rig = DrawerRig(count: 12)
        rig.controller.toggle()
        rig.backend.press(lastKey)
        let started = rig.now

        rig.now = started + DrawerScroller.glideDuration / 2
        rig.controller.tick()
        #expect(rig.controller.offset > 0)
        #expect(rig.controller.offset < 1004)
        #expect(rig.controller.isAnimating)

        rig.now = started + 1
        rig.controller.tick()
        #expect(rig.controller.offset == 1004)
        #expect(!rig.controller.isAnimating)
    }
}

extension DrawerController {
    /// The id of the selected tile, for the tests.
    var selectedID: String? {
        selected.map { records[$0].id }
    }
}

extension FakeWindowing.Call {
    var isRise: Bool {
        if case .rise = self { return true }
        return false
    }
}
