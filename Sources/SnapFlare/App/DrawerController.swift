import AppKit
import Combine
import os

#if DEBUG
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "drawer")
#endif

/// The screen the drawer is on: all of it, and what the menu bar and the Dock leave of it.
struct DrawerScreen: Equatable, Sendable {
    var frame: CGRect
    var visible: CGRect
}

/// What puts the drawer on screen and takes it away again: the panel, and the animations of it.
@MainActor
protocol DrawerWindowing: AnyObject {
    /// Brings the drawer up from the bottom of the screen to `frame`. Turns it around when it is
    /// on its way down.
    func rise(to frame: CGRect)
    /// Gives the drawer another size, after tiles went. Keeps it where it is on screen.
    func resize(to frame: CGRect)
    /// Makes room for a drag that began on the drawer: out of sight and out of the way of the
    /// mouse, but not closed, because the drag came from its window. `rise` brings it back,
    /// `fall` takes it down.
    func stepAside()
    /// Takes the drawer down and off the screen.
    func fall()
}

/// What the drawer reads of the system and of the rest of the app. Closures, so that a test can
/// say what the screen, the clock and the capture state are.
struct DrawerEnvironment {
    /// The screen to open on: where the pointer is. Nil when there is none.
    var screen: @MainActor () -> DrawerScreen?
    /// The modifiers of the drawer's own shortcut, which the hand may still hold for the first
    /// key it presses.
    var triggerModifiers: @MainActor () -> HotKeyBinding.Modifiers
    /// Whether a capture is under way. The drawer does not open then.
    var isCapturing: @MainActor () -> Bool
    /// Whether the user asked the system for less motion.
    var reduceMotion: @MainActor () -> Bool
    /// Seconds on a clock that only goes forward, for the animations.
    var now: @MainActor () -> TimeInterval
    /// The date, for the expiry of the records.
    var date: @MainActor () -> Date
    /// Closes what the drawer takes the place of when it opens: the popover and the thumbnail at
    /// the corner of the screen.
    var dismissOthers: @MainActor () -> Void
}

/// The logic of the recents drawer (F-013): when it opens and closes, what a key, the wheel, the
/// pointer and a click do, what the tiles ask of the records, and which tile has its preview
/// on screen.
///
/// It owns no view. The panel and the row of tiles read what they draw from here, and tell it
/// what the user did; `onChange` says that something they draw has changed. The preview has a
/// window of its own, which it tells what to show (`DrawerPeeking`).
@MainActor
final class DrawerController {
    /// Why the drawer closed.
    enum CollapseReason: Equatable, Sendable {
        /// The shortcut again.
        case hotKey
        /// Esc.
        case closeKey
        /// A tile was copied, and its check has been shown.
        case copied
        /// A tile was sent to the editor.
        case edited
        /// A tile was pinned to the screen.
        case pinned
        /// A tile was dragged out of the drawer and something took it.
        case dragged
        /// A capture is starting.
        case captureStarted
        /// Something failed, and an alert is about to say so; or the copy never finished.
        case failure
        /// A click outside, another app or space, the displays, the lock or sleep.
        case trigger(DrawerTriggers.Reason)
    }

    /// How long the check of a copied tile shows before the drawer goes down.
    static let checkDuration: TimeInterval = 0.4
    /// How long a copy may take before the drawer gives up on its check and goes down.
    static let copyTimeout: TimeInterval = 2

    private let recents: any DrawerRecents
    private let windowing: any DrawerWindowing
    private let peeking: any DrawerPeeking
    private let scheduler: any Scheduler
    private let triggers: DrawerTriggers
    private let environment: DrawerEnvironment
    private var keys: SessionHotKeys!
    private var observers: [AnyCancellable] = []

    private var model = DrawerModel(records: [])
    private var scroller = DrawerScroller()
    /// Records that were deleted and that the list has not let go of yet: they stay out of the
    /// drawer in the meantime, until it is opened again.
    private var deleting: Set<String> = []
    private var copyWork: ScheduledWork?

    /// The screen that the drawer opened on, until it opens again.
    private(set) var screen: DrawerScreen?
    /// Whether the drawer is open: from the moment it is summoned until the moment it is told to
    /// go down, while the animations may still run. A summon while it goes down opens it again.
    private(set) var isOpen = false
    /// The tile under the pointer.
    private(set) var hovered: Int?
    /// The tile whose copy is under way. The drawer takes no more input meanwhile.
    private(set) var copying: String?
    /// The tile whose copy has succeeded, and shows its check.
    private(set) var checked: String?
    /// Whether a drag out of the drawer is under way: from the moment its session began until the
    /// moment it ends, or the drawer is opened again.
    private(set) var isDragging = false
    /// What the drawer is cleaning the list of in the background, for a test to wait for.
    private(set) var pruning: Task<Void, Never>?
    /// The original that the preview is reading for the screen, for a test to wait for.
    private(set) var peekLoading: Task<Void, Never>?
    /// Where the window of the preview is on the screen while there is one, and zero when there is
    /// none. A click on it is not a click outside the drawer.
    private(set) var peekFrame = CGRect.zero
    /// The tile the preview is for: the one on screen, or the one it waits for.
    private var peekedID: String?

    /// Called when something that is drawn has changed: tiles, selection, scroll, check.
    var onChange: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - peeking: The window of the preview.
    ///   - keys: Registers the session's hot keys.
    init(
        recents: any DrawerRecents, windowing: any DrawerWindowing, peeking: any DrawerPeeking,
        keys backend: any SessionKeyBackend, scheduler: any Scheduler, triggers: DrawerTriggers,
        environment: DrawerEnvironment
    ) {
        self.recents = recents
        self.windowing = windowing
        self.peeking = peeking
        self.scheduler = scheduler
        self.triggers = triggers
        self.environment = environment
        keys = SessionHotKeys(backend: backend, scheduler: scheduler) { [weak self] command in
            self?.press(command)
        }
        observers = [
            recents.observeRecords { [weak self] in self?.recordsChanged($0) },
            recents.observeCopied { [weak self] in self?.copiedChanged($0) },
        ]
    }

    // MARK: - What the views draw

    /// The tiles, newest first.
    var records: [RecentRecord] { model.records }
    /// The selected tile; nil only when there is none.
    var selected: Int? { model.selected }
    /// Who moved the selection last: the buttons show only for the mouse.
    var owner: DrawerModel.Owner { model.owner }
    var isEmpty: Bool { model.records.isEmpty }
    /// How far the row is scrolled.
    var offset: CGFloat { scroller.offset }
    /// Whether frames have to be drawn: something is gliding or nudging.
    var isAnimating: Bool { scroller.isMoving }

    /// Where the drawer is on screen, for the screen it opened on.
    var frame: CGRect {
        guard let screen else { return .zero }
        return DrawerGeometry.frame(
            count: model.records.count, screen: screen.frame, visible: screen.visible)
    }

    /// The buttons that the tile shows: only the one the mouse has selected and the pointer is
    /// on, and not while a copy is under way.
    func buttons(for index: Int) -> DrawerGeometry.Buttons {
        guard isOpen, !isDragging, copying == nil, model.owner == .mouse, hovered == index,
            model.selected == index, model.records.indices.contains(index)
        else { return .none }
        return model.records[index].isDamaged ? .deleteOnly : .copyPinAndDelete
    }

    /// How far a nudge pushes the row off its place at the moment it is drawn.
    func nudgeShift() -> CGFloat {
        scroller.nudgeShift(at: environment.now())
    }

    /// The picture of the tile `index` in the drawer, where it is drawn now: with the row scrolled
    /// and, for the moment it takes, nudged. A drag out of the tile and a pin from it start there.
    func pictureFrame(ofTile index: Int) -> CGRect {
        DrawerGeometry.pictureFrameInDrawer(index, offset: scroller.offset)
            .offsetBy(dx: nudgeShift(), dy: 0)
    }

    // MARK: - Opening and closing

    /// The shortcut: opens the drawer, or closes it when it is open. While the drawer goes down
    /// it is not open, so this opens it again.
    func toggle() {
        if isOpen {
            collapse(.hotKey)
        } else {
            summon()
        }
    }

    private func summon() {
        // A capture owns the keyboard and the screen; the drawer waits for it.
        guard !environment.isCapturing(), let screen = environment.screen() else { return }
        environment.dismissOthers()
        self.screen = screen
        // What was deleted the last time is gone from the list by now, or could not be deleted and
        // is still in it: then it is to be seen again, as it is in the popover.
        deleting.removeAll()
        model = DrawerModel(records: shownRecords(of: recents.records))
        scroller.reset()
        hovered = nil
        copying = nil
        checked = nil
        copyWork?.cancel()
        copyWork = nil
        // A drag that was under way is over as far as the drawer is concerned: it is a new
        // drawer, and the end of that drag is ignored.
        isDragging = false
        isOpen = true
        keys.begin(trigger: environment.triggerModifiers())
        startWatching()
        windowing.rise(to: frame)
        // Records that expired since the last write are deleted in the background; the ones the
        // drawer shows are already filtered by their age.
        pruning = Task { [recents] in await recents.prune() }
        #if DEBUG
            log.info("drawer opened with \(self.model.records.count, privacy: .public) records")
        #endif
        changed()
    }

    /// Watches for what takes the drawer away without a key of its own (`DrawerTriggers`). A click
    /// on the preview is a click on the drawer: it leaves both as they are.
    private func startWatching() {
        triggers.start(
            { [weak self] point in
                guard let self else { return false }
                return frame.contains(point) || peekFrame.contains(point)
            },
            { [weak self] reason in self?.collapse(.trigger(reason)) })
    }

    /// Takes the drawer down. The session keys and the watching end at once, not when the
    /// animation does. Does nothing when the drawer is not open.
    ///
    /// During a drag out of the drawer the window stays, out of sight: the session came from it,
    /// and closing it might end the session. It goes down when the session ends (`dragEnded`).
    func collapse(_ reason: CollapseReason = .hotKey) {
        guard isOpen else { return }
        isOpen = false
        keys.end()
        triggers.stop()
        copyWork?.cancel()
        copyWork = nil
        copying = nil
        checked = nil
        hovered = nil
        if !isDragging { windowing.fall() }
        #if DEBUG
            log.info("drawer closed: \(String(describing: reason), privacy: .public)")
        #endif
        changed()
    }

    // MARK: - Keys, wheel, pointer and clicks

    /// A key of the session.
    func press(_ command: DrawerCommand) {
        guard isOpen, !isDragging, copying == nil else { return }
        run(model.press(command, viewport: viewport))
    }

    /// The wheel or the trackpad moved the row by `delta` points.
    func wheel(by delta: CGFloat) {
        guard isOpen, !isDragging, copying == nil else { return }
        if scroller.scroll(by: delta, maxOffset: maxOffset) {
            model.wheelScrolled()
        }
        changed()
    }

    /// The pointer moved to `point` of the drawer, over the tile `index`.
    func pointerMoved(to point: CGPoint, over index: Int?) {
        guard isOpen, !isDragging, copying == nil else { return }
        hovered = index
        model.pointerMoved(to: point, over: index)
        changed()
    }

    /// The tile under the pointer is another one without the pointer having moved, because the
    /// row scrolled under it, or the pointer left the drawer.
    func hoverChanged(to index: Int?) {
        guard isOpen, !isDragging, hovered != index else { return }
        hovered = index
        changed()
    }

    /// A press on the tile `index`, on its picture or on one of its buttons.
    func click(on index: Int, target: DrawerGeometry.Target) {
        guard isOpen, !isDragging, copying == nil else { return }
        run(model.click(index, on: target))
    }

    // MARK: - Dragging out

    /// What a drag out of the tile `index` carries: the promise of the file of its original. Nil
    /// when there is nothing to drag out: the drawer is closed, a copy or another drag is under
    /// way, the tile is not there, or its record is damaged.
    func dragPromise(forTile index: Int) -> ScreenshotFilePromise? {
        guard isOpen, !isDragging, copying == nil, model.records.indices.contains(index),
            !model.records[index].isDamaged
        else { return nil }
        return recents.dragPromise(for: model.records[index].id)
    }

    /// The session of the drag began. The drawer makes room for it: the session keys end, so that
    /// Esc is the drag's own to cancel with, the watching ends, the preview goes and does not come
    /// back, and the window steps aside.
    func dragBegan() {
        guard isOpen, !isDragging else { return }
        isDragging = true
        keys.end()
        triggers.stop()
        hovered = nil
        model.endPeek()
        windowing.stepAside()
        #if DEBUG
            log.info("drawer drag began")
        #endif
        changed()
    }

    /// The session of the drag ended. A drop that something took closes the drawer for good. A
    /// drop that nothing took, on nothing or cancelled with Esc, brings the drawer back as it
    /// was, to try again. An end that comes after the drawer was closed, or opened again, is
    /// either the end of the window's wait, or not for this drawer at all.
    func dragEnded(accepted: Bool) {
        guard isDragging else { return }
        isDragging = false
        #if DEBUG
            log.info("drawer drag ended: \(accepted ? "accepted" : "cancelled", privacy: .public)")
        #endif
        guard isOpen else {
            // Something closed the drawer during the drag, and its window has waited for the end.
            windowing.fall()
            return
        }
        if accepted {
            collapse(.dragged)
        } else {
            keys.begin(trigger: environment.triggerModifiers())
            startWatching()
            windowing.rise(to: frame)
            changed()
        }
    }

    /// One frame of an animation.
    func tick() {
        guard scroller.isMoving else { return }
        scroller.advance(to: environment.now())
        changed()
    }

    // MARK: - What a key or a click asks for

    private var viewport: DrawerViewport {
        DrawerViewport(offset: scroller.offset, width: frame.width)
    }

    private var maxOffset: CGFloat {
        DrawerGeometry.maxOffset(count: model.records.count, viewport: frame.width)
    }

    private func run(_ effects: [DrawerModel.Effect]) {
        for effect in effects { perform(effect) }
        changed()
    }

    private func perform(_ effect: DrawerModel.Effect) {
        switch effect {
        case .reveal(let index):
            // Counted from where the row is going, so that keys in a quick row add up.
            let target = DrawerGeometry.revealOffset(
                for: index, current: scroller.target, count: model.records.count,
                viewport: frame.width)
            scroller.move(
                to: target, maxOffset: maxOffset, animated: !environment.reduceMotion(),
                now: environment.now())
        case .bump(let edge):
            if !environment.reduceMotion() { scroller.nudge(edge, now: environment.now()) }
        case .copy(let id):
            copy(id)
        case .edit(let id):
            // The editor opens at once, and says so itself when it cannot: the drawer is gone
            // before an alert can be shown.
            recents.edit(id)
            collapse(.edited)
        case .pin(let id):
            pin(id)
        case .delete(let id):
            delete(id)
        case .close:
            collapse(.closeKey)
        }
    }

    /// Pins the original to the screen, from where the picture of the tile is, and takes the
    /// drawer down at once, as for the editor: Pin reads the original in the background, and says
    /// itself when it cannot (an alert, after the drawer has gone).
    private func pin(_ id: String) {
        guard let index = model.records.firstIndex(where: { $0.id == id }) else { return }
        let tile = pictureFrame(ofTile: index).offsetBy(dx: frame.minX, dy: frame.minY)
        recents.pin(id, from: tile)
        collapse(.pinned)
    }

    /// The keys end now, at the moment of the copy, so that a second press cannot copy again. The
    /// drawer stays for the check, which comes when the copy has succeeded.
    private func copy(_ id: String) {
        copying = id
        keys.end()
        copyWork = scheduler.schedule(after: Self.copyTimeout) { [weak self] in
            self?.collapse(.failure)
        }
        recents.copy(id)
    }

    private func copiedChanged(_ id: String?) {
        guard isOpen, let id, id == copying, checked == nil else { return }
        checked = id
        copyWork?.cancel()
        copyWork = scheduler.schedule(after: Self.checkDuration) { [weak self] in
            self?.collapse(.copied)
        }
        changed()
    }

    /// The model has taken the tile out already. The record goes in the background; the tiles
    /// behind it moved up, and the drawer is narrower when they all fit.
    private func delete(_ id: String) {
        deleting.insert(id)
        recents.delete(id)
        scroller.clamp(maxOffset: maxOffset)
        windowing.resize(to: frame)
    }

    // MARK: - The list changed

    /// A record was added, expired or deleted, or turned out to be damaged.
    private func recordsChanged(_ records: [RecentRecord]) {
        // The ones that are gone from the list are no longer to be kept out of it.
        deleting.formIntersection(records.map(\.id))
        guard isOpen else { return }
        let shown = shownRecords(of: records)
        guard shown != model.records else { return }
        model.replace(records: shown)
        scroller.clamp(maxOffset: maxOffset)
        windowing.resize(to: frame)
        changed()
    }

    /// What the drawer shows of the list: not what has expired, by the days that are set now, and
    /// not what is being deleted.
    private func shownRecords(of records: [RecentRecord]) -> [RecentRecord] {
        let now = environment.date()
        let retention = recents.retention
        return records.filter {
            !deleting.contains($0.id) && !retention.isExpired(capturedAt: $0.capturedAt, now: now)
        }
    }

    // MARK: - The preview

    /// Brings the window of the preview to what the model says it should be: the picture of the
    /// selected tile while a preview is wanted and the drawer is there to be looked at, nothing
    /// otherwise. It runs at every change, and does something only when the tile it is for is
    /// another one.
    private func syncPeek() {
        let wanted = isOpen && !isDragging && model.isPeeking ? model.selectedRecord : nil
        guard wanted?.id != peekedID else { return }
        peekLoading?.cancel()
        peekLoading = nil
        peekedID = wanted?.id
        guard let record = wanted else {
            peeking.hide()
            peekFrame = .zero
            return
        }
        peekLoading = Task { [weak self] in await self?.showPeek(of: record) }
    }

    /// Reads the original of the record and puts it on the screen, unless the preview has moved
    /// on to another tile, or gone, in the meantime. The picture of the tile before stays until
    /// this one is there, so that moving along the row does not blink.
    private func showPeek(of record: RecentRecord) async {
        let picture = await recents.original(of: record.id)
        guard !Task.isCancelled, peekedID == record.id, let screen else { return }
        guard let picture else {
            // There is nothing to show for this tile: its original is gone or cannot be decoded,
            // which the records have logged. The preview goes, and no alert says more.
            peeking.hide()
            peekFrame = .zero
            return
        }
        // The size on the screen it was taken on, which is what the geometry lays out.
        let scale = max(1, CGFloat(record.details?.scale ?? 1))
        let size = CGSize(
            width: CGFloat(picture.width) / scale, height: CGFloat(picture.height) / scale)
        let layout = PeekGeometry.layout(picture: size, visible: screen.visible, drawer: frame)
        peekFrame = layout.frame
        peeking.show(picture, layout: layout)
    }

    private func changed() {
        syncPeek()
        onChange?()
    }
}
