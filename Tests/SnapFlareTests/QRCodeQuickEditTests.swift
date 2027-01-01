import AppKit
import Combine
import Testing

@testable import SnapFlare

/// The QR codes in the editing of a selection in place (F-019, M11.3), with synthesized events on
/// a view that is in no window: that a badge is on a code of the selection and only of it, that it
/// goes while the selection is changed, that it is not under the bar, that Open ends the editing and
/// Esc takes a kept card down before it ends anything. How the card looks over the picture of a
/// screen, and the real pointer, are for the L4 steps.
@MainActor
@Suite("QRCodeQuickEdit", MainActorWorkload())
struct QRCodeQuickEditTests {
    /// A display of 1000 × 700 points, with the origin of its own: not that of the global space.
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)
    private let barSize = CGSize(width: 480, height: 52)

    private let inside = QRCode(
        payload: QRPayload(decoded: "https://example.com"),
        rect: CGRect(x: 350, y: 250, width: 100, height: 100))
    private let outside = QRCode(
        payload: QRPayload(decoded: "Hello, SnapFlare!"),
        rect: CGRect(x: 50, y: 50, width: 100, height: 100))
    /// A text of many lines in the same place as `inside`: its card has a chevron.
    private let note = QRCode(
        payload: QRPayload(
            decoded: (1...40).map { "Line \($0) of a long text." }.joined(separator: "\n")),
        rect: CGRect(x: 350, y: 250, width: 100, height: 100))
    /// The same near the lower edge of the selection: under its badge there is little room.
    private let lowNote = QRCode(
        payload: QRPayload(
            decoded: (1...40).map { "Line \($0) of a long text." }.joined(separator: "\n")),
        rect: CGRect(x: 350, y: 395, width: 100, height: 100))

    @MainActor
    private final class Log {
        var copied: [String] = []
        var opened: [URL] = []
        var results: [QuickEditResult] = []
    }

    @MainActor
    private struct Rig {
        let controller: QuickEditController
        let view: QuickEditLayerView
        let scan: QRCodeScan
        let log: Log
        let applied: AppliedCursors
        /// What times the card: when it comes, when it goes.
        let clock: ManualScheduler

        var overlay: QRCodeOverlayView { view.qrOverlay }
        var shown: [QRBadgeView] { overlay.badges.filter { !$0.isHidden } }
    }

    private func make(
        _ codes: [QRCode], isOn: Bool = true, region: CGRect? = nil,
        window: (size: CGSize, shown: CGRect)? = nil, tool: EditorTool? = nil
    ) -> Rig {
        let log = Log()
        let scan = QRCodeScan(found: codes, isOn: isOn)
        let shot =
            window.map {
                Shot(
                    image: TestImages.redBlue(
                        width: Int($0.size.width * 2), height: Int($0.size.height * 2)), scale: 2)
            } ?? Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2)
        let controller = QuickEditController(
            display: display, shot: shot,
            region: region ?? window.map { CGRect(origin: .zero, size: $0.size) } ?? selection,
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            pictureFrame: window?.shown, qr: scan, scheduler: ManualScheduler())
        // A tool that has attributes has a card, where the button of the tool is.
        if let tool { controller.state.selectTool(tool) }
        let applied = AppliedCursors()
        let clock = ManualScheduler()
        let view = QuickEditLayerView(
            controller: controller, locale: Locale(identifier: "en"),
            cursorKeeper: CursorKeeper(apply: applied.apply, repeater: FakeRepeater().repeater),
            qrActions: .init(
                copy: { log.copied.append($0) }, open: { log.opened.append($0) }),
            qrScheduler: clock)
        controller.setBarSize(barSize)
        if tool != nil {
            controller.setToolFrames([
                .select: CGRect(x: 44, y: 8, width: 32, height: 36),
                .arrow: CGRect(x: 80, y: 8, width: 32, height: 36),
                .rectangle: CGRect(x: 116, y: 8, width: 32, height: 36),
            ])
        }
        controller.setCardSize(CGSize(width: 260, height: 120))
        controller.onFinish = { log.results.append($0) }
        return Rig(
            controller: controller, view: view, scan: scan, log: log, applied: applied,
            clock: clock)
    }

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    // MARK: The controller

    @Test("the scan of the editing is told the selection from the start, and as it changes")
    func regionFollowsTheSelection() {
        let rig = make([inside, outside])
        #expect(rig.scan.region == selection)

        rig.controller.state.selectTool(.select)
        // The arrow keys move the selection by a point, which is a change of what is kept.
        let right = EditorKeyEvent(keyCode: 124, characters: "", modifiers: [])
        #expect(rig.controller.handle(right))

        #expect(rig.scan.region == rig.controller.region)
        #expect(rig.scan.region != selection)
    }

    @Test("the search is ended with the editing, and what it found after is thrown away")
    func finishEndsTheSearch() async {
        let started = Started()
        let scan = QRCodeScan(detect: {
            await started.wait()
            return []
        })
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: selection, visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, qr: scan, scheduler: ManualScheduler())
        // The search began with the editing.
        #expect(scan.isScanning)

        controller.cancel()

        #expect(!scan.isScanning)
        await started.release()
    }

    /// A gate that the search waits at, so that the test says when it is over.
    private actor Started {
        private var continuation: CheckedContinuation<Void, Never>?
        private var released = false

        func wait() async {
            if released { return }
            await withCheckedContinuation { continuation = $0 }
        }

        func release() {
            released = true
            continuation?.resume()
            continuation = nil
        }
    }

    // MARK: The layer

    @Test("the overlay of the codes is the last view of the layer, over the bar and the card")
    func overlayIsOnTop() {
        let rig = make([inside])

        #expect(rig.view.subviews.last === rig.overlay)
        #expect(rig.overlay.frame == rig.view.bounds)
    }

    @Test("the button is shown on the bar of the editing")
    func buttonIsOnTheBar() {
        let rig = make([inside])

        // The bar is SwiftUI in a hosting view; what it holds is for `QuickEditBarTests`. The
        // scan it is given is the editing's own.
        #expect(rig.controller.qr === rig.scan)
        #expect(rig.scan.buttonState == .showing(1))
    }

    @Test(
        "a code in the selection has a badge, in the middle of it on the display; one outside has none"
    )
    func badgeOnACodeOfTheSelection() {
        let rig = make([inside, outside])

        #expect(rig.shown.count == 1)
        // The middle of (350, 250, 100, 100) is (400, 300).
        #expect(rig.shown[0].frame == CGRect(x: 386, y: 286, width: 28, height: 28))
    }

    @Test("a code that the selection cuts has no badge")
    func cutCode() {
        let rig = make([inside], region: CGRect(x: 400, y: 200, width: 300, height: 300))

        #expect(rig.shown.isEmpty)
        #expect(rig.scan.buttonState == .empty)
    }

    @Test(
        "the badges are not shown while the selection is changed, nor a card that was kept, and the badges are when it is let go of"
    )
    func hiddenWhileAdjusting() {
        let rig = make([inside])
        #expect(!rig.overlay.isHidden)
        rig.shown[0].onPress?()
        #expect(rig.overlay.card != nil)

        // The bottom edge of the selection, in the middle of it.
        rig.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 500, y: 500), in: rig.view))
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 500, y: 520), in: rig.view))
        #expect(rig.controller.isAdjusting)
        #expect(rig.overlay.isHidden)
        #expect(rig.overlay.hover.shown == nil)

        rig.view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 500, y: 520), in: rig.view))
        #expect(!rig.controller.isAdjusting)
        #expect(!rig.overlay.isHidden)
        #expect(rig.shown.count == 1)
        // The card did not wait, with the badges hidden, to come back.
        #expect(rig.overlay.card == nil)
    }

    @Test("a badge is where the picture of a window is shown, which can be smaller than it is")
    func windowPicture() {
        let rig = make(
            [
                QRCode(
                    payload: QRPayload(decoded: "x"),
                    rect: CGRect(x: 200, y: 100, width: 200, height: 200))
            ],
            window: (
                CGSize(width: 600, height: 400), CGRect(x: 100, y: 120, width: 300, height: 200)
            ))

        // Shown at half: the middle of the code is (300, 200) in the picture, and on the display
        // (100 + 150, 120 + 100) = (250, 220).
        #expect(rig.shown.count == 1)
        #expect(rig.shown[0].frame.midX == 250)
        #expect(rig.shown[0].frame.midY == 220)
    }

    @Test("a badge is not put under the bar")
    func notUnderTheBar() throws {
        // All of the display is the selection, so the bar is in it, at the bottom.
        let whole = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let bar = try #require(make([inside], region: whole).controller.layout.bar)
        // A small code in the middle of the bar. It is in the picture, so the selection does not
        // cut it: it is the bar that is over it.
        let under = QRCode(
            payload: QRPayload(decoded: "under"),
            rect: CGRect(x: bar.midX - 20, y: bar.midY - 20, width: 40, height: 40))
        #expect(QRCodeGeometry.isKept(under.rect, in: whole))

        let rig = make([inside, under], region: whole)

        // The one that is in the clear has its badge; the one that the bar is over does not.
        let badges = rig.overlay.badges
        try #require(badges.count == 2)
        #expect(!badges[0].isHidden)
        #expect(badges[1].isHidden)
    }

    @Test("a badge is not put under the card of the attributes of the tool either")
    func notUnderTheCard() throws {
        let whole = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let card = try #require(
            make([inside], region: whole, tool: .rectangle).controller.layout.card
        ).frame
        let under = QRCode(
            payload: QRPayload(decoded: "under"),
            rect: CGRect(x: card.midX - 20, y: card.midY - 20, width: 40, height: 40))
        #expect(QRCodeGeometry.isKept(under.rect, in: whole))

        let rig = make([inside, under], region: whole, tool: .rectangle)

        let badges = rig.overlay.badges
        try #require(badges.count == 2)
        #expect(!badges[0].isHidden)
        #expect(badges[1].isHidden)
    }

    @Test("a code that sticks out of the selection by a hair has its badge kept in the selection")
    func badgeKeptInTheSelection() {
        // 0.9 points over the left edge of the selection, which is let through as kept.
        let edge = QRCode(
            payload: QRPayload(decoded: "edge"),
            rect: CGRect(x: 299.1, y: 250, width: 100, height: 100))
        let rig = make([edge])

        #expect(rig.shown.count == 1)
        // The middle of the part that is in the selection is 349.55, and of the code, 349.1.
        #expect(rig.shown[0].frame.minX == 336)
    }

    // MARK: The mouse

    @Test("a badge takes the mouse; the rest of the display is the layer's, as it was")
    func hitTest() {
        let rig = make([inside])

        #expect(rig.view.hitTest(CGPoint(x: 400, y: 300)) === rig.shown[0])
        #expect(rig.view.hitTest(CGPoint(x: 360, y: 260)) === rig.view)
        #expect(rig.view.hitTest(CGPoint(x: 900, y: 100)) === rig.view)
    }

    @Test("the pointer is the arrow over a badge")
    func arrowOverABadge() {
        let rig = make([inside])
        rig.controller.state.selectTool(.pen)

        rig.view.mouseMoved(with: mouse(.mouseMoved, at: CGPoint(x: 400, y: 300), in: rig.view))
        #expect(rig.applied.all.last === NSCursor.arrow)

        rig.view.mouseMoved(with: mouse(.mouseMoved, at: CGPoint(x: 370, y: 270), in: rig.view))
        #expect(rig.applied.all.last !== NSCursor.arrow)
    }

    @Test("a badge is a control: what is under it is not what the mouse is on")
    func badgeIsAControl() {
        let rig = make([inside])

        #expect(rig.view.isOverControls(CGPoint(x: 400, y: 300)))
        #expect(!rig.view.isOverControls(CGPoint(x: 360, y: 260)))
    }

    @Test("a press on a badge is not a drawing: the layer is not told of the mouse")
    func pressOnABadge() {
        let rig = make([inside])
        rig.controller.state.selectTool(.pen)
        let before = rig.controller.state.annotations.count

        let hit = rig.view.hitTest(CGPoint(x: 400, y: 300))
        hit?.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 400, y: 300), in: rig.view))
        hit?.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 400, y: 300), in: rig.view))

        #expect(rig.controller.state.annotations.count == before)
        #expect(rig.overlay.hover.isPinned)
        #expect(rig.overlay.card != nil)
    }

    // MARK: A press on the card, with events that go the whole way

    /// The layer in a window that is out of sight, so that what is pressed goes where the system
    /// takes it: to what is hit, and up the chain of responders from there, with the monitors of
    /// the application looking on.
    private func inAWindow(_ rig: Rig) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 1000, height: 700),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = rig.view
        window.orderFrontRegardless()
        settle(rig)
        return window
    }

    /// Lets the views that are SwiftUI have their sizes, and the layer work what they are out.
    private func settle(_ rig: Rig, for seconds: TimeInterval = 0.03) {
        for _ in 0..<6 {
            rig.view.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: seconds))
        }
    }

    private func send(
        _ type: NSEvent.EventType, at point: CGPoint, in rig: Rig, of window: NSWindow
    ) {
        let event = NSEvent.mouseEvent(
            with: type, location: rig.view.convert(point, to: nil), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        if let event { NSApp.sendEvent(event) }
    }

    /// A spot of the card where there is no button: a little under the middle of its top edge.
    private func blankSpot(of card: NSView) -> CGPoint {
        CGPoint(x: card.frame.midX, y: card.frame.minY + 3)
    }

    @Test("a press on the card where no button is neither draws nor carries, and the bar stays")
    func pressOnTheCardIsNotAPressOnThePicture() throws {
        for tool in [EditorTool.pen, .arrow, .rectangle, .select] {
            let rig = make([inside], tool: tool)
            let window = inAWindow(rig)
            defer { window.orderOut(nil) }
            rig.overlay.hover.badgePressed(0)
            settle(rig)
            let card = try #require(rig.overlay.card, "\(tool)")
            let spot = blankSpot(of: card)
            // A view is asked in the points of its superview, which is the window's in here.
            let asked = rig.view.superview.map { rig.view.convert(spot, to: $0) } ?? spot
            #expect(rig.view.hitTest(asked) != nil)
            #expect(rig.view.hitTest(asked) !== rig.view, "the card is what is under \(spot)")
            let before = rig.controller.region
            let frame = card.frame

            send(.leftMouseDown, at: spot, in: rig, of: window)
            #expect(!rig.controller.isDragging, "pressed: \(tool)")
            #expect(rig.controller.layout.bar != nil, "the bar stays: \(tool)")
            #expect(!rig.overlay.isHidden, "\(tool)")

            send(.leftMouseDragged, at: CGPoint(x: spot.x + 3, y: spot.y + 2), in: rig, of: window)
            send(.leftMouseUp, at: CGPoint(x: spot.x + 3, y: spot.y + 2), in: rig, of: window)
            settle(rig)

            #expect(rig.controller.region == before, "the selection did not move: \(tool)")
            #expect(rig.controller.state.annotations.isEmpty, "\(tool)")
            #expect(rig.controller.state.draft == nil, "\(tool)")
            #expect(rig.overlay.card != nil, "the card is still up: \(tool)")
            #expect(rig.overlay.card?.frame == frame, "and has not moved by itself: \(tool)")
            #expect(rig.log.results.isEmpty, "\(tool)")
        }
    }

    /// The middle of the chevron of the card of a text that is folded, where a press shows all of
    /// it: before the line, which is before the one button there is.
    private func chevronSpot(of card: NSView) -> CGPoint {
        let side = QRCodeCardView.buttonSide
        let inset =
            QRCodeCardView.width - QRCodeCardView.trailing - side - QRCodeCardView.dividerSpace
            - side / 2
        return CGPoint(
            x: card.frame.minX + inset, y: card.frame.minY + QRCodeCardView.rowInset + side / 2)
    }

    @Test("the chevron of the card shows all of it where it is, and the bar and the selection stay")
    func chevronPress() throws {
        for tool in [EditorTool.pen, .rectangle, .select] {
            let rig = make([note], tool: tool)
            let window = inAWindow(rig)
            defer { window.orderOut(nil) }
            rig.overlay.hover.badgePressed(0)
            settle(rig)
            let card = try #require(rig.overlay.card, "\(tool)")
            let folded = card.frame
            let before = rig.controller.region

            send(.leftMouseDown, at: chevronSpot(of: card), in: rig, of: window)
            send(.leftMouseUp, at: chevronSpot(of: card), in: rig, of: window)
            settle(rig)

            #expect(rig.overlay.cardModel?.isExpanded == true, "unfolded: \(tool)")
            #expect(rig.overlay.card === card, "the same card, not another: \(tool)")
            #expect(card.frame.minY == folded.minY, "it grew from where it was: \(tool)")
            #expect(card.frame.height > folded.height, "\(tool)")
            #expect(rig.controller.layout.bar != nil, "the bar stays: \(tool)")
            #expect(!rig.overlay.isHidden, "\(tool)")
            #expect(!rig.controller.isDragging, "\(tool)")
            #expect(rig.controller.region == before, "the selection did not move: \(tool)")
            #expect(rig.log.results.isEmpty, "\(tool)")
        }
    }

    /// The text field that SwiftUI puts in `view` for the words that can be selected.
    private func selectableWords(in view: NSView) -> NSTextField? {
        if let text = view as? NSTextField { return text }
        for sub in view.subviews {
            if let found = selectableWords(in: sub) { return found }
        }
        return nil
    }

    @Test("⌘C with words of the card selected is theirs: it does not end the editing")
    func copyKeyWithWordsSelected() throws {
        let rig = make([note], tool: .pen)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.overlay.hover.badgePressed(0)
        settle(rig)
        let card = try #require(rig.overlay.card)
        send(.leftMouseDown, at: chevronSpot(of: card), in: rig, of: window)
        send(.leftMouseUp, at: chevronSpot(of: card), in: rig, of: window)
        settle(rig)
        #expect(rig.overlay.cardModel?.isExpanded == true)
        let command = EditorKeyEvent(keyCode: 8, characters: "c", modifiers: [.command])

        // Words of the card are selected, and have the keyboard of the window, as a press and a
        // drag on them give it (which the system does, and is for the L4 steps).
        let words = try #require(selectableWords(in: card))
        words.selectText(nil)
        let editor = try #require(words.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 0, length: 12))
        #expect(window.hasFieldEditorFocus)

        // The key is not the editing's: it is left to the words, which the system copies (the
        // menu), as the right-click menu of the card does.
        #expect(!rig.controller.handle(command))
        #expect(rig.log.results.isEmpty, "the screenshot is not copied, and the editing goes on")
        #expect(!rig.controller.isFinished)

        // The words let go of the keyboard, and the key is ✓ again.
        #expect(window.makeFirstResponder(nil))
        #expect(rig.controller.handle(command))
        #expect(rig.controller.isFinished)
    }

    @Test("the keyboard is the editing's again when the card that had words selected goes")
    func keyboardComesBackWhenTheCardGoes() throws {
        let command = EditorKeyEvent(keyCode: 8, characters: "c", modifiers: [.command])
        let escape = EditorKeyEvent(keyCode: 53, characters: "", modifiers: [])
        for way in ["Esc", "Copy"] {
            let rig = make([note], tool: .pen)
            let window = inAWindow(rig)
            defer { window.orderOut(nil) }
            rig.overlay.hover.badgePressed(0)
            settle(rig)
            let card = try #require(rig.overlay.card, "\(way)")
            send(.leftMouseDown, at: chevronSpot(of: card), in: rig, of: window)
            send(.leftMouseUp, at: chevronSpot(of: card), in: rig, of: window)
            settle(rig)
            let words = try #require(selectableWords(in: card), "\(way)")
            words.selectText(nil)
            #expect(window.hasFieldEditorFocus, "the words have the keyboard: \(way)")

            if way == "Esc" {
                #expect(rig.controller.handle(escape), "\(way)")
            } else {
                rig.overlay.copy(note)
            }
            settle(rig)

            // The card is gone, and the keyboard is not left in a field that is not there: ⌘C
            // and the arrow keys would be a field's that nobody can see.
            #expect(rig.overlay.card == nil, "the card went: \(way)")
            #expect(!window.hasFieldEditorFocus, "and the keyboard of its words with it: \(way)")
            #expect(rig.controller.handle(command), "⌘C is ✓ again: \(way)")
            #expect(rig.controller.isFinished, "\(way)")
        }
    }

    @Test("a press on the chevron of a card that is up from hovering keeps it, and unfolds it")
    func chevronPressOnAHoveredCard() throws {
        let rig = make([note], tool: .pen)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.overlay.hover.badgeEntered(0)
        rig.clock.advance(by: QRCodeHover.showDelay + 0.01)
        settle(rig)
        let card = try #require(rig.overlay.card)
        #expect(!rig.overlay.hover.isPinned)

        send(.leftMouseDown, at: chevronSpot(of: card), in: rig, of: window)
        send(.leftMouseUp, at: chevronSpot(of: card), in: rig, of: window)
        settle(rig)
        #expect(rig.overlay.cardModel?.isExpanded == true)
        #expect(rig.overlay.hover.isPinned)

        // The pointer leaves, and the time for the card to go passes: it was pressed, it is kept.
        rig.overlay.hover.cardExited()
        rig.overlay.hover.badgeExited(0)
        rig.clock.advance(by: QRCodeHover.hideDelay + 5)
        #expect(rig.overlay.card === card)
        #expect(rig.controller.layout.bar != nil)
    }

    @Test("every spot of a card that is shown all is the card's, and the picture gets none")
    func shownCardTakesItsWholeArea() throws {
        // A press on the words is taken by the text of SwiftUI, which then waits for the mouse in
        // a loop of its own and does not come back to a test: so the spots are asked for, and not
        // pressed. What is under a spot is what a press on it reaches.
        for tool in [EditorTool.pen, .rectangle, .select] {
            let rig = make([note], tool: tool)
            let window = inAWindow(rig)
            defer { window.orderOut(nil) }
            rig.overlay.hover.badgePressed(0)
            settle(rig)
            let card = try #require(rig.overlay.card, "\(tool)")
            try #require(rig.overlay.cardModel).isExpanded = true
            settle(rig)
            let shown = card.frame
            #expect(shown.height > 100, "shown all: \(tool)")

            for column in 0..<8 {
                for row in 0..<12 {
                    let spot = CGPoint(
                        x: shown.minX + shown.width * (CGFloat(column) + 0.5) / 8,
                        y: shown.minY + shown.height * (CGFloat(row) + 0.5) / 12)
                    let asked = rig.view.superview.map { rig.view.convert(spot, to: $0) } ?? spot
                    let hit = rig.view.hitTest(asked)
                    #expect(
                        hit != nil && hit !== rig.view && hit?.isDescendant(of: card) == true,
                        "the card is not what is under \(spot): \(tool)")
                }
            }
        }
    }

    @Test("a card near the lower edge is shown all under its badge, within the room it has")
    func cardNearTheEdgeStaysUnder() throws {
        let rig = make([lowNote], tool: .pen)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.overlay.hover.badgePressed(0)
        settle(rig)
        let card = try #require(rig.overlay.card)
        let badge = rig.overlay.badges[0].frame
        #expect(card.frame.minY == badge.maxY + QRCodeGeometry.cardGap, "under it, to begin with")

        send(.leftMouseDown, at: chevronSpot(of: card), in: rig, of: window)
        send(.leftMouseUp, at: chevronSpot(of: card), in: rig, of: window)
        settle(rig)

        let area = rig.controller.visibleArea.insetBy(dx: 8, dy: 8)
        #expect(rig.overlay.cardModel?.isExpanded == true)
        #expect(card.frame.minY == badge.maxY + QRCodeGeometry.cardGap, "still under it")
        #expect(area.contains(card.frame), "\(card.frame) is not in \(area)")
        #expect(card.frame.maxY == area.maxY, "and as far down as the room goes")
        #expect(rig.overlay.card === card)
        #expect(rig.controller.layout.bar != nil)
    }

    @Test("the right button on the card does not give the editing up, and keeps the card")
    func rightPressOnTheCard() throws {
        let rig = make([inside], tool: .pen)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.overlay.hover.badgePressed(0)
        settle(rig)
        let card = try #require(rig.overlay.card)
        let spot = blankSpot(of: card)

        send(.rightMouseDown, at: spot, in: rig, of: window)
        send(.rightMouseUp, at: spot, in: rig, of: window)

        #expect(rig.log.results.isEmpty)
        #expect(rig.overlay.card != nil)
        #expect(rig.controller.layout.bar != nil)
    }

    @Test("a press on a card that is up from hovering only keeps it up, wherever the pointer goes")
    func pressKeepsAHoveredCard() throws {
        let rig = make([inside], tool: .pen)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        // The pointer stays on the badge for the moment that brings the card up.
        rig.overlay.hover.badgeEntered(0)
        rig.clock.advance(by: QRCodeHover.showDelay + 0.01)
        settle(rig)
        let card = try #require(rig.overlay.card)
        #expect(!rig.overlay.hover.isPinned)

        send(.leftMouseDown, at: blankSpot(of: card), in: rig, of: window)
        send(.leftMouseUp, at: blankSpot(of: card), in: rig, of: window)
        #expect(rig.overlay.hover.isPinned)

        // The pointer leaves the card and the badge, and the time for the card to go passes.
        rig.overlay.hover.cardExited()
        rig.overlay.hover.badgeExited(0)
        rig.clock.advance(by: QRCodeHover.hideDelay + 5)
        #expect(rig.overlay.card != nil)
        #expect(rig.controller.layout.bar != nil)
    }

    @Test("a press outside takes the card that was kept down, and the press is the picture's")
    func pressOutsideTakesTheCardDown() throws {
        let rig = make([inside], tool: .rectangle)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.overlay.hover.badgePressed(0)
        settle(rig)
        #expect(rig.overlay.card != nil)

        // Inside the selection and clear of the badge and the card.
        let spot = CGPoint(x: 650, y: 230)
        send(.leftMouseDown, at: spot, in: rig, of: window)
        #expect(rig.overlay.card == nil)
        #expect(rig.controller.isDragging, "the press went on to the rectangle tool")
        send(.leftMouseUp, at: spot, in: rig, of: window)
    }

    // MARK: A press on the bar and on the card of the attributes

    @Test("a press that comes up from the bar, where no button took it, is not the picture's")
    func pressFromTheBar() throws {
        // All of the display is the selection, so the bar is over the picture that is pressed.
        let whole = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let rig = make([], region: whole, tool: .pen)
        let bar = try #require(rig.controller.layout.bar)
        let spot = CGPoint(x: bar.maxX - 3, y: bar.midY)
        #expect(rig.view.isOverControls(spot))

        rig.view.mouseDown(with: mouse(.leftMouseDown, at: spot, in: rig.view))
        let moved = CGPoint(x: spot.x - 40, y: spot.y - 30)
        rig.view.mouseDragged(with: mouse(.leftMouseDragged, at: moved, in: rig.view))
        rig.view.mouseUp(with: mouse(.leftMouseUp, at: moved, in: rig.view))

        #expect(!rig.controller.isDragging)
        #expect(rig.controller.state.annotations.isEmpty)
        #expect(rig.controller.state.draft == nil)
        #expect(rig.controller.region == whole)
    }

    @Test("nor is one that comes up from the card of the attributes")
    func pressFromTheAttributeCard() throws {
        let whole = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let rig = make([], region: whole, tool: .rectangle)
        let card = try #require(rig.controller.layout.card?.frame)
        let spot = CGPoint(x: card.minX + 3, y: card.midY)
        #expect(rig.view.isOverControls(spot))

        rig.view.mouseDown(with: mouse(.leftMouseDown, at: spot, in: rig.view))
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: spot.x - 40, y: spot.y), in: rig.view))
        rig.view.mouseUp(
            with: mouse(.leftMouseUp, at: CGPoint(x: spot.x - 40, y: spot.y), in: rig.view))

        #expect(!rig.controller.isDragging)
        #expect(rig.controller.state.annotations.isEmpty)
        #expect(rig.controller.region == whole)
    }

    @Test("what follows a press on the bar does not set the cursor of the picture it goes over")
    func pressFromTheBarLeavesTheCursor() throws {
        let whole = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let rig = make([], region: whole, tool: .pen)
        let bar = try #require(rig.controller.layout.bar)
        let spot = CGPoint(x: bar.maxX - 3, y: bar.midY)
        rig.view.mouseDown(with: mouse(.leftMouseDown, at: spot, in: rig.view))
        let before = rig.applied.all.count

        // Over the picture under the bar the cursor would be the pen's, if this were a drag of
        // the picture, and it is not: it began on the bar.
        let over = CGPoint(x: spot.x - 40, y: spot.y + 300)
        rig.view.mouseDragged(with: mouse(.leftMouseDragged, at: over, in: rig.view))
        #expect(rig.applied.all.count == before, "the drag")

        rig.view.mouseUp(with: mouse(.leftMouseUp, at: over, in: rig.view))
        #expect(rig.applied.all.count == before, "the release")
    }

    @Test("a press on the picture goes on as before, and so does what follows it")
    func pressOnThePicture() {
        let rig = make([], tool: .rectangle)

        rig.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 400, y: 300), in: rig.view))
        #expect(rig.controller.isDragging)
        rig.view.mouseDragged(
            with: mouse(.leftMouseDragged, at: CGPoint(x: 500, y: 380), in: rig.view))
        rig.view.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 500, y: 380), in: rig.view))

        #expect(rig.controller.state.annotations.count == 1)
    }

    // MARK: Open, and Esc

    @Test("Open opens the page and ends the editing: the panel covers the display")
    func openEndsTheEditing() throws {
        let rig = make([inside])
        rig.shown[0].onPress?()

        rig.overlay.open(inside)

        #expect(rig.log.opened == [try #require(URL(string: "https://example.com"))])
        #expect(rig.log.results == [.cancelled])
        #expect(rig.controller.isFinished)
    }

    @Test("Copy leaves the editing as it is")
    func copyKeepsTheEditing() {
        let rig = make([inside])

        rig.overlay.copy(inside)

        #expect(rig.log.copied == ["https://example.com"])
        #expect(rig.log.results.isEmpty)
    }

    @Test("Esc takes down a card that was kept before it ends anything, and ends the editing after")
    func escapeTakesTheCardFirst() {
        let rig = make([inside])
        rig.shown[0].onPress?()
        #expect(rig.overlay.card != nil)

        rig.controller.escape()
        #expect(rig.overlay.card == nil)
        #expect(rig.log.results.isEmpty)

        rig.controller.escape()
        #expect(rig.log.results == [.cancelled])
    }

    @Test("Esc is the editing's own while no card is kept")
    func escapeWithNoCard() {
        let rig = make([inside])

        rig.controller.escape()

        #expect(rig.log.results == [.cancelled])
    }
}
