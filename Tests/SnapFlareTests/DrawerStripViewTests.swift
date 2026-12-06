import AppKit
import Testing

@testable import SnapFlare

/// The strip of tiles, with synthesized events and no window: a window would make the test
/// process a foreground app. What these tests cannot reach, the tracking area of a real window
/// and the frames of a real display, are for the L4 steps of F-013.
@MainActor
@Suite("DrawerStripView")
struct DrawerStripViewTests {
    /// What the decoder was asked for, and which pictures it cannot make.
    private final class Decodes: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        private var broken: Set<String> = []

        func ask(_ id: String) -> Bool {
            lock.withLock {
                asked.append(id)
                return !broken.contains(id)
            }
        }
        func breakPicture(_ id: String) { lock.withLock { _ = broken.insert(id) } }
        func count(of id: String) -> Int { lock.withLock { asked.filter { $0 == id }.count } }
        var all: [String] { lock.withLock { asked } }
    }

    /// The drag sessions the strip started. They are only written down: a real one needs the
    /// screen.
    @MainActor
    private final class Drags {
        private(set) var items: [NSDraggingItem] = []

        func started(_ item: NSDraggingItem) { items.append(item) }
    }

    @MainActor
    private struct Harness {
        let rig: DrawerRig
        let strip: DrawerStripView
        let thumbnails: RecentThumbnails
        let decodes: Decodes
        let drags: Drags

        var controller: DrawerController { rig.controller }
        var recents: FakeRecents { rig.recents }
    }

    private let english = Locale(identifier: "en")

    private func harness(count: Int, damaged: Set<Int> = [], open: Bool = true) -> Harness {
        let rig = DrawerRig(count: count, damaged: damaged)
        let decodes = Decodes()
        let thumbnails = RecentThumbnails { id in
            decodes.ask(id) ? PreviewDrawer.picture(for: id) : nil
        }
        let strip = DrawerStripView(
            controller: rig.controller, thumbnails: thumbnails, locale: english,
            now: { RecentFixtures.now })
        // Weak, as the app's owner of both has it: the strip holds the controller, and a pending
        // picture must not reach a controller whose rig is gone.
        rig.controller.onChange = { [weak strip] in strip?.update() }
        strip.frame = CGRect(origin: .zero, size: rig.frame(count: count).size)
        let drags = Drags()
        strip.startDrag = { _, item in drags.started(item) }
        if open { rig.controller.toggle() }
        return Harness(
            rig: rig, strip: strip, thumbnails: thumbnails, decodes: decodes, drags: drags)
    }

    // MARK: Events and places

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func crossing(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    /// A scroll event: a trackpad's, in points, or a wheel's, in lines.
    private func scroll(dx: Int32 = 0, dy: Int32 = 0, precise: Bool = true) -> NSEvent {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: precise ? .pixel : .line, wheelCount: 2,
            wheel1: dy, wheel2: dx, wheel3: 0)!
        return NSEvent(cgEvent: event)!
    }

    private func move(_ h: Harness, to point: CGPoint) {
        h.strip.mouseMoved(with: mouse(.mouseMoved, at: point))
    }

    /// Moves the pointer over `point` far enough to take the selection.
    private func hover(_ h: Harness, at point: CGPoint) {
        move(h, to: CGPoint(x: point.x - 10, y: point.y))
        move(h, to: point)
    }

    private func click(_ h: Harness, at point: CGPoint) {
        h.strip.mouseDown(with: mouse(.leftMouseDown, at: point))
        h.strip.mouseUp(with: mouse(.leftMouseUp, at: point))
    }

    private func center(_ frame: CGRect) -> CGPoint { CGPoint(x: frame.midX, y: frame.midY) }

    /// The middle of the picture of a tile.
    private func body(_ index: Int, offset: CGFloat = 0) -> CGPoint {
        center(
            DrawerGeometry.pictureFrame.offsetBy(
                dx: tileOrigin(index, offset).x, dy: tileOrigin(index, offset).y))
    }

    private func button(_ frame: CGRect, of index: Int, offset: CGFloat = 0) -> CGPoint {
        center(frame.offsetBy(dx: tileOrigin(index, offset).x, dy: tileOrigin(index, offset).y))
    }

    private func tileOrigin(_ index: Int, _ offset: CGFloat) -> CGPoint {
        DrawerGeometry.cellFrame(index, offset: offset).origin
    }

    /// Lets the decoders finish: the pictures of `ids` are in the cache when this returns.
    private func settle(_ h: Harness, _ ids: [String]) async {
        for _ in 0..<1000 where !ids.allSatisfy(h.thumbnails.isCached) {
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    // MARK: - Which tiles are drawn

    @Test("only the tiles in view and one more on each side have a view, however many records")
    func onlyTheVisibleTilesAreDrawn() {
        let h = harness(count: 300)
        let width = h.strip.bounds.width

        #expect(
            h.strip.tileIndexes
                == Array(
                    DrawerGeometry.visibleRange(count: 300, offset: 0, viewport: width, overscan: 1)
                )
        )
        h.controller.wheel(by: 5_000)
        let offset = h.controller.offset
        #expect(offset == 5_000)
        #expect(
            h.strip.tileIndexes
                == Array(
                    DrawerGeometry.visibleRange(
                        count: 300, offset: offset, viewport: width, overscan: 1)))
        // The views are reused: scrolling far does not leave views behind.
        #expect(h.strip.subviews.count <= 12)
    }

    @Test("a tile is where the controller says the row is, with room for its ring around it")
    func slotsFollowTheRow() {
        let h = harness(count: 30)

        #expect(h.strip.slotFrame(0) == CGRect(x: 14, y: 8, width: 188, height: 149))
        #expect(h.strip.slotFrame(1) == CGRect(x: 202, y: 8, width: 188, height: 149))
        h.controller.wheel(by: 100)
        #expect(h.strip.slotFrame(1) == CGRect(x: 102, y: 8, width: 188, height: 149))
    }

    @Test("a nudge at the end of the row pushes the tiles sideways for a moment")
    func nudgeMovesTheTiles() {
        let h = harness(count: 12)
        h.rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.leftArrow, modifiers: []))
        #expect(h.controller.isAnimating)

        h.rig.now += 0.045
        h.controller.tick()

        let slot = h.strip.slotFrame(0)
        #expect(slot != nil)
        #expect(slot!.minX != 14)
    }

    // MARK: - What a tile is given

    @Test("each tile is given its selection, its buttons and its check")
    func tilesAreGivenTheirState() {
        let h = harness(count: 12)

        #expect(h.strip.shown(at: 0)?.isSelected == true)
        #expect(h.strip.shown(at: 1)?.isSelected == false)
        #expect(h.strip.shown(at: 1)?.buttons == DrawerGeometry.Buttons.none)

        hover(h, at: body(2))
        #expect(h.strip.shown(at: 0)?.isSelected == false)
        #expect(h.strip.shown(at: 2)?.isSelected == true)
        #expect(h.strip.shown(at: 2)?.buttons == .copyPinAndDelete)
        #expect(h.strip.shown(at: 3)?.buttons == DrawerGeometry.Buttons.none)

        h.strip.mouseExited(with: crossing(.mouseExited))
        #expect(h.strip.shown(at: 2)?.buttons == DrawerGeometry.Buttons.none)
    }

    @Test("a damaged tile shows only the Delete button")
    func damagedTileShowsDelete() {
        let h = harness(count: 12, damaged: [2])

        hover(h, at: body(2))

        #expect(h.strip.shown(at: 2)?.buttons == .deleteOnly)
    }

    @Test("a tile that was copied is given its check")
    func copiedTileIsChecked() {
        let h = harness(count: 12)
        h.recents.copySucceeds = true

        h.rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.returnKey, modifiers: []))

        #expect(h.strip.shown(at: 0)?.isChecked == true)
        #expect(h.strip.shown(at: 1)?.isChecked == false)
    }

    // MARK: - Pictures

    @Test("a picture is asked for when its tile comes into view, and drawn when it arrives")
    func picturesArrive() async {
        let h = harness(count: 30)
        let ids = Array(h.rig.ids.prefix(3))
        #expect(h.strip.shown(at: 0)?.picture == nil)

        await settle(h, ids)

        #expect(h.strip.shown(at: 0)?.picture != nil)
        #expect(h.strip.shown(at: 2)?.picture != nil)
    }

    @Test("a damaged tile never asks for a picture")
    func damagedAsksForNothing() async {
        let h = harness(count: 6, damaged: [1])
        let readable = h.rig.ids.enumerated().filter { $0.offset != 1 }.map(\.element)

        await settle(h, readable)

        #expect(!h.decodes.all.contains(h.rig.ids[1]))
        #expect(h.strip.shown(at: 1)?.picture == nil)
        #expect(h.strip.shown(at: 0)?.picture != nil)
    }

    @Test("the pictures a little beyond the view are decoded ahead, and no more than that")
    func picturesAreDecodedAhead() async {
        let h = harness(count: 60)
        let ids = h.rig.ids

        await settle(h, Array(ids.prefix(14)))

        #expect(h.thumbnails.isCached(ids[13]))
        #expect(!h.thumbnails.isCached(ids[30]))
    }

    @Test("a picture that cannot be decoded is not asked for again until the drawer opens again")
    func brokenPictureIsNotRetried() async {
        let h = harness(count: 12, open: false)
        let id = h.rig.ids[0]
        h.decodes.breakPicture(id)
        h.rig.controller.toggle()
        await settle(h, Array(h.rig.ids.dropFirst().prefix(5)))
        #expect(h.decodes.count(of: id) == 1)

        for _ in 0..<5 { h.strip.update() }
        await settle(h, Array(h.rig.ids.dropFirst().prefix(5)))
        #expect(h.decodes.count(of: id) == 1)

        h.controller.collapse()
        h.controller.toggle()
        for _ in 0..<500 where h.decodes.count(of: id) < 2 {
            try? await Task.sleep(for: .milliseconds(2))
        }
        #expect(h.decodes.count(of: id) == 2)
    }

    // MARK: - The fade

    @Test("the row fades only at an edge past which it goes on")
    func fades() {
        let h = harness(count: 300)
        #expect(h.strip.fades == (0, DrawerStripView.fadeWidth))

        h.controller.wheel(by: 500)
        #expect(h.strip.fades == (DrawerStripView.fadeWidth, DrawerStripView.fadeWidth))

        h.controller.wheel(by: 1_000_000)
        #expect(h.strip.fades == (DrawerStripView.fadeWidth, 0))

        #expect(harness(count: 3).strip.fades == (0, 0))
    }

    // MARK: - The pointer

    @Test("the pointer over a tile hovers it, and takes the selection once it has travelled")
    func pointerHovers() {
        let h = harness(count: 12)

        move(h, to: body(2))
        #expect(h.controller.hovered == 2)
        #expect(h.controller.owner == .keyboard)
        #expect(h.controller.selected == 0)

        move(h, to: CGPoint(x: body(2).x + 10, y: body(2).y))
        #expect(h.controller.owner == .mouse)
        #expect(h.controller.selected == 2)

        h.strip.mouseExited(with: crossing(.mouseExited))
        #expect(h.controller.hovered == nil)
    }

    @Test("the pointer over the insets of the drawer or a gap between tiles hovers nothing")
    func pointerOverNothing() {
        let h = harness(count: 12)

        move(h, to: CGPoint(x: 5, y: 95))
        #expect(h.controller.hovered == nil)
        move(h, to: CGPoint(x: DrawerGeometry.tileMaxX(0) + 6, y: 95))
        #expect(h.controller.hovered == nil)
    }

    @Test("when the row scrolls under a pointer that rests, the tile under it is hovered")
    func hoverFollowsTheScroll() {
        let h = harness(count: 30)
        move(h, to: body(0))
        #expect(h.controller.hovered == 0)

        h.controller.wheel(by: DrawerGeometry.pitch)

        #expect(h.controller.hovered == 1)
    }

    @Test("a drawer that opens again does not remember where the pointer was")
    func reopeningForgetsThePointer() {
        let h = harness(count: 30)
        move(h, to: body(0))
        h.controller.collapse()

        h.controller.toggle()
        h.controller.wheel(by: DrawerGeometry.pitch)

        #expect(h.controller.hovered == nil)
    }

    // MARK: - The wheel

    @Test("a trackpad scrolls the row against its delta, as it scrolls any content")
    func trackpadScrolls() {
        let h = harness(count: 300)

        h.strip.scrollWheel(with: scroll(dx: -80))
        #expect(h.controller.offset == 80)

        h.strip.scrollWheel(with: scroll(dx: 30))
        #expect(h.controller.offset == 50)
    }

    @Test("a vertical wheel scrolls the row sideways, and a notch of it is more than a point")
    func wheelScrolls() {
        let h = harness(count: 300)

        h.strip.scrollWheel(with: scroll(dy: -30))
        #expect(h.controller.offset == 30)

        h.strip.scrollWheel(with: scroll(dy: -2, precise: false))
        #expect(h.controller.offset > 32)
    }

    @Test("the wheel scrolls and selects nothing")
    func wheelDoesNotSelect() {
        let h = harness(count: 300)

        h.strip.scrollWheel(with: scroll(dx: -500))

        #expect(h.controller.selected == 0)
    }

    // MARK: - Clicks

    @Test("a click on a picture opens the editor, and the drawer goes down")
    func clickEdits() {
        let h = harness(count: 12)

        click(h, at: body(1))

        #expect(h.recents.calls.contains("edit \(h.rig.ids[1])"))
        #expect(!h.controller.isOpen)
    }

    @Test("a click on Copy copies, on Pin pins and on Delete deletes, while the tile shows them")
    func clickButtons() {
        let h = harness(count: 12)
        hover(h, at: body(1))

        click(h, at: button(DrawerGeometry.copyButtonFrame, of: 1))
        #expect(h.recents.calls.contains("copy \(h.rig.ids[1])"))

        let pinning = harness(count: 12)
        hover(pinning, at: body(1))
        click(pinning, at: button(DrawerGeometry.pinButtonFrame, of: 1))
        #expect(pinning.recents.calls.contains("pin \(pinning.rig.ids[1])"))
        #expect(!pinning.recents.calls.contains("edit \(pinning.rig.ids[1])"))
        #expect(!pinning.controller.isOpen)

        let other = harness(count: 12)
        hover(other, at: body(1))
        click(other, at: button(DrawerGeometry.deleteButtonFrame, of: 1))
        #expect(other.recents.calls.contains("delete \(other.rig.ids[1])"))
        #expect(other.controller.records.count == 11)
    }

    @Test("where a button would be, a click on a tile the pointer has not taken is a click on it")
    func hiddenButtonsAreNotThere() {
        let h = harness(count: 12)

        click(h, at: button(DrawerGeometry.copyButtonFrame, of: 1))

        #expect(h.recents.calls.contains("edit \(h.rig.ids[1])"))
        #expect(!h.recents.calls.contains("copy \(h.rig.ids[1])"))
    }

    @Test("a press that is released on something else is not a click")
    func releaseElsewhereIsNoClick() {
        let h = harness(count: 12)

        h.strip.mouseDown(with: mouse(.leftMouseDown, at: body(1)))
        h.strip.mouseUp(with: mouse(.leftMouseUp, at: body(2)))

        #expect(h.recents.calls.isEmpty)
        #expect(h.controller.isOpen)
    }

    @Test("a click in the insets of the drawer does nothing")
    func clickInTheInsets() {
        let h = harness(count: 12)

        click(h, at: CGPoint(x: 5, y: 95))
        click(h, at: CGPoint(x: 400, y: 160))

        #expect(h.recents.calls.isEmpty)
        #expect(h.controller.isOpen)
    }

    @Test("a right click does nothing")
    func rightClick() {
        let h = harness(count: 12)

        h.strip.rightMouseDown(with: mouse(.rightMouseDown, at: body(1)))

        #expect(h.recents.calls.isEmpty)
        #expect(h.controller.isOpen)
        #expect(h.controller.selected == 0)
    }

    @Test("a click on a damaged tile does nothing, and its Delete button deletes")
    func damagedClick() {
        let h = harness(count: 12, damaged: [1])
        click(h, at: body(1))
        #expect(h.recents.calls.isEmpty)

        hover(h, at: body(1))
        click(h, at: button(DrawerGeometry.deleteButtonFrame, of: 1))
        #expect(h.recents.calls == ["delete \(h.rig.ids[1])"])
    }

    @Test("the first press on an inactive window counts, and the drawer takes every hit itself")
    func firstMouseAndHits() {
        let h = harness(count: 12)

        #expect(h.strip.acceptsFirstMouse(for: nil))
        #expect(!h.strip.mouseDownCanMoveWindow)
        #expect(h.strip.hitTest(body(1)) === h.strip)
        #expect(h.strip.hitTest(CGPoint(x: -5, y: 5)) == nil)
    }

    // MARK: - Dragging out

    /// `point` moved `distance` points to the right.
    private func right(_ point: CGPoint, by distance: CGFloat) -> CGPoint {
        CGPoint(x: point.x + distance, y: point.y)
    }

    private func press(_ h: Harness, at point: CGPoint) {
        h.strip.mouseDown(with: mouse(.leftMouseDown, at: point))
    }

    private func dragged(_ h: Harness, to point: CGPoint) {
        h.strip.mouseDragged(with: mouse(.leftMouseDragged, at: point))
    }

    private func release(_ h: Harness, at point: CGPoint) {
        h.strip.mouseUp(with: mouse(.leftMouseUp, at: point))
    }

    /// Presses on `start` and moves `distance` points to the right, with the button down.
    private func drag(_ h: Harness, from start: CGPoint, by distance: CGFloat) {
        press(h, at: start)
        dragged(h, to: right(start, by: distance))
    }

    @Test("a press on a picture that moves past the threshold starts one drag, and is no click")
    func dragStartsOnce() {
        let h = harness(count: 12)
        let start = body(1)

        press(h, at: start)
        dragged(h, to: right(start, by: 3))
        #expect(h.drags.items.isEmpty)
        dragged(h, to: right(start, by: 5))
        dragged(h, to: right(start, by: 40))
        release(h, at: right(start, by: 40))

        #expect(h.drags.items.count == 1)
        #expect(h.recents.calls == ["drag \(h.rig.ids[1])"])
        #expect(h.controller.isOpen)
    }

    @Test("a press that moves less than the threshold and lets go is a click")
    func shortMoveIsAClick() {
        let h = harness(count: 12)
        let start = body(1)

        press(h, at: start)
        dragged(h, to: right(start, by: 2))
        release(h, at: right(start, by: 2))

        #expect(h.drags.items.isEmpty)
        #expect(h.recents.calls.contains("edit \(h.rig.ids[1])"))
    }

    @Test("the drag carries the promise of the file, and the picture follows the pointer in place")
    func dragItem() throws {
        let h = harness(count: 12)
        h.controller.wheel(by: 100)

        drag(h, from: body(1, offset: 100), by: 10)

        let item = try #require(h.drags.items.first)
        #expect(item.item as AnyObject === h.recents.lastPromise)
        #expect(item.draggingFrame == DrawerGeometry.pictureFrameInDrawer(1, offset: 100))
        let image = item.imageComponents?.first?.contents as? NSImage
        #expect(image?.size == CGSize(width: 176, height: 112))
    }

    @Test("a drag that begins while the row is nudged follows the picture where it is drawn")
    func dragItemDuringANudge() throws {
        let h = harness(count: 12)
        h.rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.leftArrow, modifiers: []))
        h.rig.now += DrawerScroller.bumpDuration / 2

        drag(h, from: body(1), by: 10)

        let item = try #require(h.drags.items.first)
        let resting = DrawerGeometry.pictureFrameInDrawer(1, offset: 0)
        #expect(abs(item.draggingFrame.minX - (resting.minX + DrawerScroller.bumpDistance)) < 0.01)
        #expect(item.draggingFrame.minY == resting.minY)
    }

    @Test("a press on a button never turns into a drag, and letting go elsewhere is no click")
    func buttonPressIsNotADrag() {
        let h = harness(count: 12)
        hover(h, at: body(1))
        let copy = button(DrawerGeometry.copyButtonFrame, of: 1)
        let away = CGPoint(x: copy.x, y: copy.y - 60)

        press(h, at: copy)
        dragged(h, to: away)
        release(h, at: away)

        #expect(h.drags.items.isEmpty)
        #expect(h.recents.calls.isEmpty)
    }

    @Test("a damaged tile cannot be dragged, and the press is not a click either")
    func damagedIsNotDraggable() {
        let h = harness(count: 12, damaged: [1])

        drag(h, from: body(1), by: 20)
        release(h, at: right(body(1), by: 20))

        #expect(h.drags.items.isEmpty)
        #expect(h.recents.calls.isEmpty)
        #expect(!h.controller.isDragging)
    }

    @Test("a press in the insets of the drawer starts no drag")
    func insetsAreNotDraggable() {
        let h = harness(count: 12)

        drag(h, from: CGPoint(x: 5, y: 95), by: 30)

        #expect(h.drags.items.isEmpty)
        #expect(h.recents.calls.isEmpty)
    }

    @Test("when the session begins no tile is hovered, and none is when the drawer is back")
    func dragBeginsAndEndsWithoutAHover() {
        let h = harness(count: 12)
        hover(h, at: body(2))
        #expect(h.controller.hovered == 2)
        drag(h, from: body(2), by: 10)

        h.strip.dragWillBegin()

        #expect(h.controller.isDragging)
        #expect(h.controller.hovered == nil)
        #expect(h.rig.windowing.calls.last == .stepAside)
        #expect(h.strip.shown(at: 2)?.buttons == DrawerGeometry.Buttons.none)

        h.strip.dragDidEnd(operation: [])

        #expect(h.controller.isOpen)
        #expect(!h.controller.isDragging)
        // The pointer is not where it was, and the strip does not think it is.
        h.strip.update()
        #expect(h.controller.hovered == nil)
        #expect(h.strip.shown(at: 2)?.buttons == DrawerGeometry.Buttons.none)
    }

    @Test("a drop that was taken closes the drawer, and one that was not brings it back")
    func dragEnds() {
        let taken = harness(count: 12)
        taken.strip.dragWillBegin()
        taken.strip.dragDidEnd(operation: .copy)
        #expect(!taken.controller.isOpen)

        let refused = harness(count: 12)
        refused.strip.dragWillBegin()
        refused.strip.dragDidEnd(operation: [])
        #expect(refused.controller.isOpen)
        #expect(refused.rig.windowing.calls.last?.isRise == true)
    }

    @Test("a drag out only ever copies, wherever it is dropped")
    func dragOnlyCopies() {
        #expect(DrawerStripView.sourceOperationMask(for: .outsideApplication) == .copy)
        #expect(DrawerStripView.sourceOperationMask(for: .withinApplication) == .copy)
    }

    // MARK: - Tooltips

    @Test("the tooltip of a tile is its whole text, and a button says what it does")
    func toolTips() {
        let h = harness(count: 12)
        hover(h, at: body(1))
        let record = h.controller.records[1]

        #expect(
            h.strip.toolTip(at: body(1))
                == DrawerText.tooltip(of: record, now: RecentFixtures.now, locale: english))
        #expect(
            h.strip.toolTip(at: button(DrawerGeometry.copyButtonFrame, of: 1))
                == DrawerText.copyHelp(locale: english))
        #expect(
            h.strip.toolTip(at: button(DrawerGeometry.pinButtonFrame, of: 1))
                == DrawerText.pinHelp(locale: english))
        #expect(
            h.strip.toolTip(at: button(DrawerGeometry.deleteButtonFrame, of: 1))
                == DrawerText.deleteHelp(locale: english))
        #expect(h.strip.toolTip(at: CGPoint(x: 5, y: 5)) == "")
    }

    // MARK: - VoiceOver

    @Test("VoiceOver gets a list of tiles: one edits; Copy, Pin and Delete are its actions")
    func accessibility() {
        let h = harness(count: 12, damaged: [1])
        let records = h.controller.records

        #expect(h.strip.accessibilityRole() == .list)
        #expect(h.strip.accessibilityLabel() == DrawerText.accessibilityLabel(locale: english))
        let elements = (h.strip.accessibilityChildren() ?? []).compactMap {
            $0 as? NSAccessibilityElement
        }
        #expect(elements.count == 12)
        #expect(
            elements[0].accessibilityLabel()
                == DrawerText.tileLabel(of: records[0], now: RecentFixtures.now, locale: english))
        #expect(elements[0].isAccessibilitySelected())
        #expect(!elements[2].isAccessibilitySelected())
        #expect(
            elements[0].accessibilityCustomActions()?.map(\.name)
                == [
                    DrawerText.actionName(.copy, locale: english),
                    DrawerText.actionName(.pin, locale: english),
                    DrawerText.actionName(.delete, locale: english),
                ])
        #expect(
            elements[1].accessibilityCustomActions()?.map(\.name)
                == [DrawerText.actionName(.delete, locale: english)])

        #expect(elements[2].accessibilityPerformPress())
        #expect(h.recents.calls.contains("edit \(h.rig.ids[2])"))
    }

    @Test("the Pin action of a tile, for VoiceOver, pins that tile")
    func accessibilityPin() throws {
        let h = harness(count: 12)
        let elements = (h.strip.accessibilityChildren() ?? []).compactMap {
            $0 as? NSAccessibilityElement
        }
        let pin = DrawerText.actionName(.pin, locale: english)
        let action = try #require(
            elements[2].accessibilityCustomActions()?.first { $0.name == pin })

        #expect(action.handler?() == true)
        #expect(h.recents.calls.contains("pin \(h.rig.ids[2])"))
        #expect(!h.controller.isOpen)
    }
}
