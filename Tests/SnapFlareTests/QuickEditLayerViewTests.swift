import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The layer of the editing of a selection in place (M10.5, F-014), with synthesized events on a
/// view that is in no window: a window would make the test process a foreground app. What these
/// tests cannot reach, whether a panel that is not the front one is sent real mouse events, the
/// cursor on the screen, and the look of the bar and the card, is for the L4 steps of F-014.
@MainActor
@Suite("QuickEditLayerView")
struct QuickEditLayerViewTests {
    /// A display of 1000 × 700 points, with the origin of its own: not that of the global space.
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)
    private let barSize = CGSize(width: 480, height: 52)
    private let cardSize = CGSize(width: 260, height: 120)

    @MainActor
    private struct Rig {
        let controller: QuickEditController
        let view: QuickEditLayerView
        let scheduler: ManualScheduler
        let applied: AppliedCursors
        let timer: FakeRepeater
        let results: QuickEditResultBox

        var clip: QuickEditClipView { view.subviews.compactMap { $0 as? QuickEditClipView }.first! }
        var canvas: EditorCanvasView { clip.subviews.compactMap { $0 as? EditorCanvasView }.first! }
        var grip: QuickEditGripView { view.subviews.compactMap { $0 as? QuickEditGripView }.first! }
        var handles: QuickEditHandlesView {
            view.subviews.compactMap { $0 as? QuickEditHandlesView }.first!
        }
        var sizeLabel: QuickEditSizeLabelView {
            view.subviews.compactMap { $0 as? QuickEditSizeLabelView }.first!
        }
        var bar: QuickEditHostingView<AnyView> {
            view.subviews.compactMap { $0 as? QuickEditHostingView<AnyView> }[0]
        }
        var card: QuickEditHostingView<AnyView> {
            view.subviews.compactMap { $0 as? QuickEditHostingView<AnyView> }[1]
        }
    }

    private func make(tool: EditorTool = .arrow, region: CGRect? = nil) -> Rig {
        let scheduler = ManualScheduler()
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: region ?? selection,
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, scheduler: scheduler)
        controller.state.selectTool(tool)
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let view = QuickEditLayerView(
            controller: controller, locale: Locale(identifier: "en"),
            cursorKeeper: CursorKeeper(apply: applied.apply, repeater: timer.repeater))
        // The sizes of the bar and the card are what the hosting views say when they are in a
        // window; here they are said.
        controller.setBarSize(barSize)
        controller.setToolFrames([
            .select: CGRect(x: 44, y: 8, width: 32, height: 36),
            .arrow: CGRect(x: 80, y: 8, width: 32, height: 36),
            .rectangle: CGRect(x: 116, y: 8, width: 32, height: 36),
        ])
        controller.setCardSize(cardSize)
        let results = QuickEditResultBox()
        controller.onFinish = { results.results.append($0) }
        return Rig(
            controller: controller, view: view, scheduler: scheduler, applied: applied,
            timer: timer, results: results)
    }

    // MARK: Events

    private func mouse(
        _ type: NSEvent.EventType, at point: CGPoint, in view: NSView,
        modifiers: NSEvent.ModifierFlags = [], clickCount: Int = 1
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: modifiers,
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: clickCount,
            pressure: 1)!
    }

    private func key(_ characters: String, code: UInt16) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code)!
    }

    private func drag(
        _ rig: Rig, from: CGPoint, to: CGPoint, modifiers: NSEvent.ModifierFlags = []
    ) {
        let view = rig.view
        view.mouseDown(with: mouse(.leftMouseDown, at: from, in: view, modifiers: modifiers))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: to, in: view, modifiers: modifiers))
        view.mouseUp(with: mouse(.leftMouseUp, at: to, in: view, modifiers: modifiers))
    }

    // MARK: Where things are

    @Test("the view is the display, and the clip is the selection with the picture of the display")
    func theClipIsTheSelection() {
        let rig = make()

        #expect(rig.view.frame.size == display.frame.size)
        #expect(rig.clip.frame == selection)
        // The clip is a window on what is under it: its own origin is where it is.
        #expect(rig.clip.bounds == CGRect(origin: selection.origin, size: selection.size))
        #expect(rig.canvas.frame.origin == CGPoint(x: -24, y: -24))
    }

    @Test("the selection is changed by moving the clip: the canvas is not touched, nor drawn again")
    func dragMovesOnlyTheClip() {
        let rig = make()
        let canvasFrame = rig.canvas.frame

        // The right edge of the selection, in the middle: a handle, which pulls it wider.
        drag(rig, from: CGPoint(x: 700, y: 350), to: CGPoint(x: 800, y: 350))

        #expect(rig.controller.region == CGRect(x: 300, y: 200, width: 500, height: 300))
        #expect(rig.clip.frame == rig.controller.region)
        #expect(rig.clip.bounds.origin == rig.controller.region.origin)
        #expect(rig.canvas.frame == canvasFrame)
    }

    @Test("the bar and the handle on it are where the layout says, and the handle is over its end")
    func barAndGrip() throws {
        let rig = make()

        let frame = try #require(rig.controller.layout.bar)
        #expect(!rig.bar.isHidden)
        #expect(rig.bar.frame == frame)
        #expect(!rig.grip.isHidden)
        #expect(rig.grip.frame == QuickEditBar.gripFrame.offsetBy(dx: frame.minX, dy: frame.minY))
    }

    /// Every view under `view`, at any depth.
    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }

    @Test("the ✕ and the ✓ are buttons of the bar like the tools are, not the squares of the crop")
    func endsOfTheBarAreBarButtons() {
        let rig = make()
        rig.bar.layoutSubtreeIfNeeded()

        let squares = descendants(of: rig.bar).filter { $0 is EditorCropButton }

        #expect(squares.isEmpty)
    }

    @Test("the handles are on the selection, and go with it")
    func handlesFollowTheSelection() {
        let rig = make()
        #expect(rig.handles.region == selection)

        drag(rig, from: CGPoint(x: 700, y: 350), to: CGPoint(x: 800, y: 350))

        #expect(rig.handles.region == CGRect(x: 300, y: 200, width: 500, height: 300))
    }

    @Test("the bar and the card are away while the selection is changed, and back when it is done")
    func hiddenWhileAdjusting() {
        let rig = make()
        #expect(!rig.bar.isHidden)

        rig.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 700, y: 350), in: rig.view))
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 750, y: 350), in: rig.view))
        #expect(rig.bar.isHidden)
        #expect(rig.grip.isHidden)
        #expect(rig.card.isHidden)

        rig.view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 750, y: 350), in: rig.view))
        #expect(!rig.bar.isHidden)
        #expect(!rig.grip.isHidden)
    }

    @Test("the card is where the layout puts it, and is away when the tool has nothing to show")
    func card() throws {
        let rig = make(tool: .arrow)
        let placement = try #require(rig.controller.layout.card)
        #expect(!rig.card.isHidden)
        #expect(rig.card.frame == placement.frame)

        // The select tool with nothing selected has no attributes: there is no card for it. The
        // views are told in the next turn of the main loop.
        rig.controller.state.selectTool(.select)
        rig.scheduler.advance(by: 0)
        #expect(rig.controller.layout.card == nil)
        #expect(rig.card.isHidden)
    }

    // MARK: The size label

    @Test("the picture under the layer has the size above the selection: nothing is drawn here")
    func sizeLabelOutside() {
        let rig = make()

        #expect(rig.sizeLabel.isHidden)
    }

    @Test("the whole display leaves no room for the size outside: it is drawn here, in the corner")
    func sizeLabelInside() {
        let whole = CGRect(origin: .zero, size: display.frame.size)
        let rig = make(region: whole)

        let words = "1000 × 700"
        #expect(!rig.sizeLabel.isHidden)
        #expect(rig.sizeLabel.string == words)
        #expect(rig.sizeLabel.frame.size == QuickEditSizeLabelView.boxSize(for: words))
        // In the corner, a little in from the top and the left of the display.
        #expect(rig.sizeLabel.frame.origin == CGPoint(x: 4, y: 4))
        #expect(whole.contains(rig.sizeLabel.frame))
    }

    @Test("the size is drawn here only as long as there is no room outside the selection")
    func sizeLabelFollowsTheSelection() {
        let rig = make(region: CGRect(origin: .zero, size: display.frame.size))
        #expect(!rig.sizeLabel.isHidden)

        // The bottom edge pulled up: there is room below the selection for the label.
        drag(rig, from: CGPoint(x: 500, y: 700), to: CGPoint(x: 500, y: 300))

        #expect(rig.controller.region == CGRect(x: 0, y: 0, width: 1000, height: 300))
        #expect(rig.sizeLabel.isHidden)
    }

    @Test(
        "what the size says is the size of the selection, and it goes when the selection leaves room"
    )
    func sizeLabelWords() {
        let rig = make(region: CGRect(x: 4, y: 4, width: 992, height: 692))

        #expect(!rig.sizeLabel.isHidden)
        #expect(rig.sizeLabel.string == "992 × 692")

        // The top edge pulled down by 100: the label has room above it now.
        drag(rig, from: CGPoint(x: 500, y: 4), to: CGPoint(x: 500, y: 104))
        #expect(rig.sizeLabel.isHidden)
    }

    @Test("the size is no target for the mouse")
    func sizeLabelIsNotHit() {
        let rig = make(region: CGRect(origin: .zero, size: display.frame.size))
        let point = CGPoint(x: rig.sizeLabel.frame.midX, y: rig.sizeLabel.frame.midY)

        #expect(rig.sizeLabel.hitTest(point) == nil)
        #expect(rig.view.hitTest(point) === rig.view)
    }

    // MARK: Hit testing

    @Test(
        "a point on the handle of the bar is the handle's, on the bar its own, on the card theirs")
    func hitTesting() throws {
        let rig = make()
        let bar = try #require(rig.controller.layout.bar)
        let card = try #require(rig.controller.layout.card?.frame)
        let onGrip = CGPoint(x: rig.grip.frame.midX, y: rig.grip.frame.midY)
        let onBar = CGPoint(x: bar.maxX - 4, y: bar.midY)

        #expect(rig.view.hitTest(onGrip) === rig.grip)
        let barHit = try #require(rig.view.hitTest(onBar))
        #expect(barHit === rig.bar || barHit.isDescendant(of: rig.bar))
        let cardHit = try #require(rig.view.hitTest(CGPoint(x: card.midX, y: card.midY)))
        #expect(cardHit === rig.card || cardHit.isDescendant(of: rig.card))
    }

    @Test(
        "every other point of the display is the layer's, and a point off the display is nobody's")
    func hitTestingTheRest() {
        let rig = make()

        // In the selection, over the canvas, which only draws.
        #expect(rig.view.hitTest(CGPoint(x: 400, y: 300)) === rig.view)
        // Outside it.
        #expect(rig.view.hitTest(CGPoint(x: 50, y: 50)) === rig.view)
        // On a handle.
        #expect(rig.view.hitTest(CGPoint(x: 300, y: 350)) === rig.view)
        #expect(rig.view.hitTest(CGPoint(x: -5, y: 10)) == nil)
        #expect(rig.view.hitTest(CGPoint(x: 1005, y: 10)) == nil)
    }

    @Test("a bar that is not shown is not in the way: the point under it is the layer's")
    func hiddenBarIsNotHit() throws {
        let rig = make()
        let bar = try #require(rig.controller.layout.bar)
        let point = CGPoint(x: bar.midX, y: bar.midY)
        rig.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 700, y: 350), in: rig.view))
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 720, y: 350), in: rig.view))

        #expect(rig.view.hitTest(point) === rig.view)
    }

    @Test("a card that is not shown is not in the way either")
    func hiddenCardIsNotHit() throws {
        let rig = make()
        let card = try #require(rig.controller.layout.card?.frame)
        let point = CGPoint(x: card.midX, y: card.midY)
        rig.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 700, y: 350), in: rig.view))
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 720, y: 350), in: rig.view))

        #expect(rig.card.isHidden)
        #expect(rig.view.hitTest(point) === rig.view)
    }

    @Test("the layer, the bar and the handle take the click that brings the panel forward")
    func firstMouse() {
        let rig = make()

        #expect(rig.view.acceptsFirstMouse(for: nil))
        #expect(rig.bar.acceptsFirstMouse(for: nil))
        #expect(rig.card.acceptsFirstMouse(for: nil))
        #expect(rig.grip.acceptsFirstMouse(for: nil))
        #expect(!rig.view.mouseDownCanMoveWindow)
        #expect(!rig.bar.mouseDownCanMoveWindow)
        #expect(!rig.grip.mouseDownCanMoveWindow)
        #expect(rig.view.acceptsFirstResponder)
    }

    // MARK: The mouse

    @Test("a drag with a tool makes an annotation at the points of the display")
    func drawing() throws {
        let rig = make(tool: .arrow)

        drag(rig, from: CGPoint(x: 400, y: 300), to: CGPoint(x: 600, y: 400))

        let annotation = try #require(rig.controller.state.annotations.first)
        #expect(annotation.kind == .arrow)
        #expect(annotation.start == CGPoint(x: 400, y: 300))
        #expect(annotation.end == CGPoint(x: 600, y: 400))
    }

    @Test("holding Shift while dragging is passed on: a rectangle is a square")
    func shift() throws {
        let rig = make(tool: .rectangle)

        drag(rig, from: CGPoint(x: 400, y: 300), to: CGPoint(x: 600, y: 350), modifiers: [.shift])

        let box = try #require(rig.controller.state.annotations.first).box
        #expect(abs(box.width - box.height) < 0.001)
        #expect(box.width > 0)
    }

    @Test("Shift is passed on while the mouse is still down, not only when it is let go")
    func shiftDuringTheDrag() throws {
        let rig = make(tool: .rectangle)
        let view = rig.view
        view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 400, y: 300), in: view))

        view.mouseDragged(
            with: mouse(
                .leftMouseDragged, at: CGPoint(x: 600, y: 350), in: view, modifiers: [.shift]))

        let box = try #require(rig.controller.state.draft).box
        #expect(abs(box.width - box.height) < 0.001)
        #expect(box.width > 0)
        view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 600, y: 350), in: view))
    }

    @Test("a drag with Option held inside the selection carries it, with any tool")
    func option() {
        let rig = make(tool: .arrow)

        drag(rig, from: CGPoint(x: 500, y: 350), to: CGPoint(x: 600, y: 360), modifiers: [.option])

        #expect(rig.controller.region == CGRect(x: 400, y: 210, width: 400, height: 300))
        #expect(rig.controller.state.annotations.isEmpty)
    }

    @Test("a click with Control held is a right click and gives up, not a press")
    func controlClick() {
        let rig = make()

        rig.view.mouseDown(
            with: mouse(
                .leftMouseDown, at: CGPoint(x: 400, y: 300), in: rig.view, modifiers: [.control]))

        #expect(rig.results.results == [.cancelled])
        #expect(rig.controller.state.annotations.isEmpty)
    }

    @Test("the right button gives up, and what follows it and the other buttons do nothing")
    func rightButton() {
        let rig = make()

        rig.view.rightMouseDown(
            with: mouse(.rightMouseDown, at: CGPoint(x: 400, y: 300), in: rig.view))
        rig.view.rightMouseDragged(
            with: mouse(.rightMouseDragged, at: CGPoint(x: 410, y: 300), in: rig.view))
        rig.view.rightMouseUp(with: mouse(.rightMouseUp, at: CGPoint(x: 410, y: 300), in: rig.view))
        rig.view.otherMouseDown(
            with: mouse(.otherMouseDown, at: CGPoint(x: 410, y: 300), in: rig.view))
        rig.view.otherMouseDragged(
            with: mouse(.otherMouseDragged, at: CGPoint(x: 420, y: 300), in: rig.view))
        rig.view.otherMouseUp(with: mouse(.otherMouseUp, at: CGPoint(x: 420, y: 300), in: rig.view))

        #expect(rig.results.results == [.cancelled])
    }

    // MARK: The handle of the bar

    @Test("a drag on the handle moves the bar by as far as the mouse went, down being down")
    func gripMovesTheBar() throws {
        let rig = make()
        let before = try #require(rig.controller.layout.bar)

        // The window counts up from its bottom: 12 points down is 12 less.
        rig.grip.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 100, y: 100), in: rig.view))
        rig.grip.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 130, y: 112), in: rig.view))

        let moved = try #require(rig.controller.layout.bar)
        #expect(rig.controller.isDraggingBar)
        #expect(moved.minX == before.minX + 30)
        #expect(moved.minY == before.minY + 12)
        #expect(rig.bar.frame == moved)
        #expect(rig.grip.frame == QuickEditBar.gripFrame.offsetBy(dx: moved.minX, dy: moved.minY))

        rig.grip.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 130, y: 112), in: rig.view))
        #expect(!rig.controller.isDraggingBar)
    }

    @Test("a handle that was not pressed reports nothing")
    func gripNotPressed() {
        let grip = QuickEditGripView(frame: CGRect(x: 0, y: 0, width: 18, height: 52))
        var reports: [String] = []
        grip.onMove = { _ in reports.append("move") }
        grip.onEnd = { reports.append("end") }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDragged, location: CGPoint(x: 5, y: 5), modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
            pressure: 1)!

        grip.mouseDragged(with: event)
        grip.mouseUp(with: event)

        #expect(reports.isEmpty)
    }

    @Test("the handle reports one end for one press")
    func gripEndsOnce() {
        let grip = QuickEditGripView(frame: CGRect(x: 0, y: 0, width: 18, height: 52))
        var reports: [String] = []
        grip.onMove = { _ in reports.append("move") }
        grip.onEnd = { reports.append("end") }
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: CGPoint(x: 5, y: 5), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }

        grip.mouseDown(with: event(.leftMouseDown))
        grip.mouseDragged(with: event(.leftMouseDragged))
        grip.mouseUp(with: event(.leftMouseUp))
        grip.mouseUp(with: event(.leftMouseUp))

        #expect(reports == ["move", "end"])
    }

    // MARK: The keyboard

    @Test("Return gives the selection, with the annotations, as the global rectangle")
    func returnConfirms() {
        let rig = make()

        rig.view.keyDown(with: key("\r", code: 36))

        // 200 down and 300 high on a display 700 high that begins at 50 is 250 up from the
        // bottom of the global space, on a display that begins at −1000.
        #expect(
            rig.results.results == [
                .confirmed(rect: CGRect(x: -700, y: 250, width: 400, height: 300), annotations: [])
            ])
    }

    @Test("a key that nothing is for is taken here and does nothing")
    func otherKey() {
        let rig = make()

        rig.view.keyDown(with: key("x", code: 7))

        #expect(rig.results.results.isEmpty)
        #expect(rig.controller.region == selection)
    }

    // MARK: The cursor

    private func move(_ rig: Rig, to point: CGPoint, modifiers: NSEvent.ModifierFlags = []) {
        rig.view.mouseMoved(with: mouse(.mouseMoved, at: point, in: rig.view, modifiers: modifiers))
    }

    @Test("over the bar the cursor is the arrow, over its handle the open hand")
    func cursorOverTheBar() throws {
        let rig = make()
        let bar = try #require(rig.controller.layout.bar)

        move(rig, to: CGPoint(x: bar.maxX - 4, y: bar.midY))
        #expect(rig.applied.all.last === NSCursor.arrow)

        move(rig, to: CGPoint(x: rig.grip.frame.midX, y: rig.grip.frame.midY))
        #expect(rig.applied.all.last === NSCursor.openHand)
    }

    @Test("over a bar and a card that are inside the selection the cursor is the arrow too")
    func cursorOverTheBarInsideTheSelection() throws {
        // The whole display is selected: the bar is inside it, and the card above the bar.
        let rig = make(tool: .rectangle, region: CGRect(x: 0, y: 0, width: 1000, height: 700))
        let bar = try #require(rig.controller.layout.bar)
        let card = try #require(rig.controller.layout.card?.frame)

        move(rig, to: CGPoint(x: bar.maxX - 4, y: bar.midY))
        #expect(rig.applied.all.last === NSCursor.arrow)

        move(rig, to: CGPoint(x: 100, y: 100))
        #expect(rig.applied.all.last === NSCursor.crosshair)

        move(rig, to: CGPoint(x: card.midX, y: card.midY))
        #expect(rig.applied.all.last === NSCursor.arrow)
    }

    @Test("over the card it is the arrow")
    func cursorOverTheCard() throws {
        let rig = make()
        let card = try #require(rig.controller.layout.card?.frame)

        move(rig, to: CGPoint(x: card.midX, y: card.midY))

        #expect(rig.applied.all.last === NSCursor.arrow)
    }

    @Test(
        "over the selection it is the cursor of the tool, outside it the arrow, on a handle a pull")
    func cursorOverThePicture() {
        let rig = make(tool: .arrow)

        move(rig, to: CGPoint(x: 500, y: 350))
        #expect(rig.applied.all.last === NSCursor.crosshair)

        move(rig, to: CGPoint(x: 100, y: 100))
        #expect(rig.applied.all.last === NSCursor.arrow)

        move(rig, to: CGPoint(x: 300, y: 350))
        #expect(rig.applied.all.last === NSCursor.resizeLeftRight)
    }

    @Test("a cursor that is the same as the last is not set again by a move, but by an update")
    func cursorIsSetOnChange() {
        let rig = make(tool: .arrow)

        move(rig, to: CGPoint(x: 500, y: 350))
        move(rig, to: CGPoint(x: 510, y: 352))
        #expect(rig.applied.all.count == 1)

        rig.view.cursorUpdate(
            with: mouse(.mouseMoved, at: CGPoint(x: 510, y: 352), in: rig.view))
        // The cursor update holds the cursor, which is set again for a while.
        #expect(rig.applied.all.count == 2)
        #expect(rig.timer.isRunning)
    }

    @Test("Option over the selection is a hand: the cursor follows the key as it is pressed")
    func cursorFollowsOption() {
        let rig = make(tool: .arrow)
        move(rig, to: CGPoint(x: 500, y: 350))
        #expect(rig.applied.all.last === NSCursor.crosshair)

        let flags = NSEvent.keyEvent(
            with: .flagsChanged, location: rig.view.convert(CGPoint(x: 500, y: 350), to: nil),
            modifierFlags: [.option], timestamp: 0, windowNumber: 0, context: nil, characters: "",
            charactersIgnoringModifiers: "", isARepeat: false, keyCode: 58)!
        rig.view.flagsChanged(with: flags)

        #expect(rig.applied.all.last === NSCursor.openHand)
    }

    @Test("while the bar is carried the cursor is the closed hand wherever the mouse is")
    func cursorWhileCarryingTheBar() {
        let rig = make()
        rig.controller.barDragged(by: CGSize(width: 10, height: 10))

        move(rig, to: CGPoint(x: 500, y: 350))

        #expect(rig.applied.all.last === NSCursor.closedHand)
    }

    @Test("letting go of the cursor stops the hold")
    func releasingTheCursor() {
        let rig = make()
        rig.view.cursorUpdate(with: mouse(.mouseMoved, at: CGPoint(x: 500, y: 350), in: rig.view))
        #expect(rig.timer.isRunning)

        rig.view.releaseCursor()

        #expect(!rig.timer.isRunning)
    }

    @Test("every layout that is put on the views is reported, for the picture under them")
    func layoutIsReported() {
        let rig = make()
        var reported: [QuickEditLayout] = []
        rig.view.onLayout = { reported.append($0) }

        drag(rig, from: CGPoint(x: 700, y: 350), to: CGPoint(x: 800, y: 350))

        #expect(!reported.isEmpty)
        #expect(reported.last == rig.controller.layout)
        #expect(reported.last?.region == CGRect(x: 300, y: 200, width: 500, height: 300))
    }
}
