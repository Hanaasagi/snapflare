import AppKit
import Testing

@testable import SnapFlare

/// The QR codes in the editor window (F-019, M11.3), in no window: that the overlay with the badges
/// is over the canvas, that a badge is where its code is on the canvas whatever the zoom, the
/// scrolling, the crop and the decoration are, and what the crop tool does to them. That the
/// pointer brings a card up on a screen is for the L4 steps.
@MainActor
@Suite("QRCodeEditorWiring", MainActorWorkload())
struct QRCodeEditorWiringTests {
    private let first = QRCode(
        payload: QRPayload(decoded: "https://example.com"),
        rect: CGRect(x: 100, y: 100, width: 120, height: 120))
    private let second = QRCode(
        payload: QRPayload(decoded: "Hello, SnapFlare!"),
        rect: CGRect(x: 500, y: 300, width: 100, height: 100))

    private struct Rig {
        let view: EditorContentView
        let state: EditorState
        let scan: QRCodeScan
    }

    private func make(
        _ codes: [QRCode], isOn: Bool = true, image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 600), panelOpen: Bool = false,
        scheduler: any Scheduler = MainScheduler()
    ) -> Rig {
        let state = EditorState(
            imageSize: image,
            viewport: CGSize(
                width: content.width, height: content.height - EditorChrome.standard.barHeight))
        if panelOpen { state.setDecorationPanel(open: true) }
        let shot = Shot(
            image: TestImages.redBlue(width: Int(image.width), height: Int(image.height)),
            scale: 1)
        let scan = QRCodeScan(found: codes, isOn: isOn)
        let view = EditorContentView(
            shot: shot, state: state, auto: AutoMosaic(state: state, detect: { [] }), qr: scan,
            onSave: {}, onCopy: {}, scheduler: scheduler)
        view.frame = CGRect(origin: .zero, size: content)
        view.layoutSubtreeIfNeeded()
        return Rig(view: view, state: state, scan: scan)
    }

    /// Where the middle of the code at `rect` should be in the overlay, from the picture's own
    /// numbers: the point of the canvas it is at, less what is scrolled away, times the zoom.
    private func expectedMiddle(of rect: CGRect, in rig: Rig) -> CGPoint {
        let visible = rig.view.scrollView.documentVisibleRect
        let pad = EditorGeometry.canvasPadding
        let frame = rig.state.frame
        let scale = rig.view.scrollView.magnification
        return CGPoint(
            x: (rect.midX - frame.minX + pad - visible.minX) * scale,
            y: (rect.midY - frame.minY + pad - visible.minY) * scale)
    }

    private func middle(of badge: QRBadgeView) -> CGPoint {
        CGPoint(x: badge.frame.midX, y: badge.frame.midY)
    }

    private func closeEnough(_ a: CGPoint, _ b: CGPoint, within tolerance: CGFloat = 1) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }

    private func scroll(_ rig: Rig, to point: CGPoint) {
        let scroll = rig.view.scrollView
        let clip = scroll.contentView
        clip.scroll(
            to: clip.constrainBoundsRect(NSRect(origin: point, size: clip.bounds.size)).origin)
        scroll.reflectScrolledClipView(clip)
    }

    // MARK: Where the overlay is

    @Test(
        "a card is kept in what can be seen of the canvas, and not under the panel while it is out")
    func cardAreaLeavesThePanel() {
        let closed = make([first])
        let open = make([first], panelOpen: true)
        let panel = open.view.qrOverlay.convert(open.view.decorationPanel.frame, from: open.view)

        let wide = closed.view.qrOverlay.cardArea()
        let narrow = open.view.qrOverlay.cardArea()

        #expect(wide.maxX > panel.minX, "with no panel out the card has the canvas to the edge")
        #expect(narrow.maxX == panel.minX, "with it out, as far as the panel and no further")
        #expect(narrow.minX == wide.minX)
        #expect(narrow.height == wide.height)
    }

    @Test("the overlay covers the canvas, over the veil of the automatic mosaic, under the panel")
    func overlayCoversTheCanvas() throws {
        let rig = make([first])
        let view = rig.view

        #expect(view.qrOverlay.frame == view.scrollView.frame)
        let order = view.subviews
        let overlay = try #require(order.firstIndex(of: view.qrOverlay))
        #expect(overlay > (try #require(order.firstIndex(of: view.overlay))))
        #expect(overlay > (try #require(order.firstIndex(of: view.cropOverlay))))
        #expect(overlay < (try #require(order.firstIndex(of: view.edgeHandle))))
        #expect(overlay < (try #require(order.firstIndex(of: view.decorationPanel))))
        // It does not take the mouse where there is nothing of it.
        #expect(view.qrOverlay.hitTest(CGPoint(x: 400, y: 300)) == nil)
    }

    @Test("a window that was given no codes has no badge, and is not in the way")
    func noCodes() {
        let rig = make([])

        #expect(rig.view.qrOverlay.badges.isEmpty)
    }

    // MARK: Where the badges are

    @Test("a badge is on its code, wherever the canvas puts it")
    func badgeOnTheCode() {
        let rig = make([first, second])

        let badges = rig.view.qrOverlay.badges
        #expect(badges.count == 2)
        #expect(closeEnough(middle(of: badges[0]), expectedMiddle(of: first.rect, in: rig)))
        #expect(closeEnough(middle(of: badges[1]), expectedMiddle(of: second.rect, in: rig)))
    }

    @Test("the badges go with the scrolling, and a code that is out of view has none")
    func followsScrolling() throws {
        let rig = make(
            [
                QRCode(
                    payload: QRPayload(decoded: "far"),
                    rect: CGRect(x: 1000, y: 600, width: 150, height: 150))
            ], image: CGSize(width: 3000, height: 2000))
        // A zoom is about the middle of what is in the window, so the top left is scrolled to.
        rig.state.actualSize()
        rig.view.layoutSubtreeIfNeeded()
        scroll(rig, to: .zero)
        let badge = try #require(rig.view.qrOverlay.badges.first)
        #expect(badge.isHidden)

        scroll(rig, to: CGPoint(x: 900, y: 500))

        #expect(!badge.isHidden)
        // The middle of the code is (1075, 675) in the picture, 24 more on the canvas, and 900
        // and 500 are scrolled away.
        #expect(closeEnough(middle(of: badge), CGPoint(x: 199, y: 199), within: 1.5))

        scroll(rig, to: CGPoint(x: 950, y: 500))
        #expect(closeEnough(middle(of: badge), CGPoint(x: 149, y: 199), within: 1.5))

        scroll(rig, to: .zero)
        #expect(badge.isHidden)
    }

    @Test("the badges are as large at every zoom, and are as far apart as the codes are")
    func followsTheZoom() {
        // Two codes near the top left, which are in view at twice the size as well, when the top
        // left is what is scrolled to.
        let a = QRCode(
            payload: QRPayload(decoded: "a"), rect: CGRect(x: 50, y: 50, width: 100, height: 100))
        let b = QRCode(
            payload: QRPayload(decoded: "b"), rect: CGRect(x: 200, y: 120, width: 100, height: 100))
        let rig = make([a, b])

        func badges(at zoom: CGFloat) -> [QRBadgeView] {
            rig.state.userZoomed(to: zoom)
            rig.view.layoutSubtreeIfNeeded()
            scroll(rig, to: .zero)
            return rig.view.qrOverlay.badges
        }
        let near = badges(at: 1)
        let nearFrames = near.map { $0.frame }
        let nearHidden = near.map { $0.isHidden }
        let far = badges(at: 2)

        #expect(near.count == 2 && far.count == 2)
        #expect(nearHidden == [false, false] && far.map { $0.isHidden } == [false, false])
        #expect(nearFrames.allSatisfy { $0.width == 28 } && far.allSatisfy { $0.frame.width == 28 })
        let dx1 = nearFrames[1].midX - nearFrames[0].midX
        let dx2 = far[1].frame.midX - far[0].frame.midX
        let dy2 = far[1].frame.midY - far[0].frame.midY
        #expect(abs(dx1 - (b.rect.midX - a.rect.midX)) <= 1)
        #expect(abs(dx2 - 2 * (b.rect.midX - a.rect.midX)) <= 1)
        #expect(abs(dy2 - 2 * (b.rect.midY - a.rect.midY)) <= 1)
    }

    @Test("a change of the state puts the badges again, a moment after it, on the main queue")
    func aChangeOfTheStatePutsTheBadgesAgain() async {
        let rig = make([first])
        let overlay = rig.view.qrOverlay
        let asked = Counter()
        let place = overlay.place
        overlay.place = { rect in
            asked.count += 1
            return place(rect)
        }

        rig.state.objectWillChange.send()
        try? await Task.sleep(for: .milliseconds(100))

        #expect(asked.count > 0)
    }

    @MainActor
    private final class Counter {
        var count = 0
    }

    // MARK: The crop

    @Test("the crop keeps the codes that are whole in it, and puts them by the new corner")
    func crop() throws {
        let rig = make([first, second])
        #expect(rig.view.qrOverlay.badges.count == 2)

        rig.state.crop(to: CGRect(x: 80, y: 80, width: 300, height: 200))

        #expect(rig.scan.region == CGRect(x: 80, y: 80, width: 300, height: 200))
        let badges = rig.view.qrOverlay.badges
        try #require(badges.count == 1)
        #expect(closeEnough(middle(of: badges[0]), expectedMiddle(of: first.rect, in: rig)))
        // The corner of the picture is not the corner of the screenshot any more: it is the
        // corner of the crop, and the code is as far from it as it is from that in the screenshot,
        // at the zoom that the canvas has now.
        let canvas = try #require(rig.view.scrollView.documentView)
        let pad = EditorGeometry.canvasPadding
        let corner = rig.view.qrOverlay.convert(CGPoint(x: pad, y: pad), from: canvas)
        let zoom = rig.view.scrollView.magnification
        #expect(abs((middle(of: badges[0]).x - corner.x) / zoom - (first.rect.midX - 80)) <= 1)
        #expect(abs((middle(of: badges[0]).y - corner.y) / zoom - (first.rect.midY - 80)) <= 1)

        rig.state.undo()
        #expect(rig.scan.region == nil)
        #expect(rig.view.qrOverlay.badges.count == 2)
    }

    @Test("reopening keeps the QR filter until confirmation, then reveals newly included codes")
    func recropCodes() {
        let rig = make([first, second])
        let cut = CGRect(x: 80, y: 80, width: 300, height: 200)
        rig.state.crop(to: cut)
        rig.state.selectTool(.crop)
        rig.state.pointerDown(at: CGPoint(x: cut.maxX, y: cut.maxY))
        rig.state.pointerUp(at: CGPoint(x: 650, y: 450), constrained: false)
        #expect(rig.view.qrOverlay.isHidden)
        #expect(rig.scan.region == cut)
        #expect(rig.scan.visibleCodes == [first])
        rig.state.applyCrop()
        #expect(!rig.view.qrOverlay.isHidden)
        #expect(rig.scan.visibleCodes == [first, second])
        rig.state.undo()
        #expect(rig.scan.visibleCodes == [first])
    }

    @Test("a crop that cuts a code through takes its badge, and the button with it")
    func cropCuts() {
        let rig = make([first])

        rig.state.crop(to: CGRect(x: 150, y: 0, width: 400, height: 400))

        #expect(rig.scan.buttonState == .empty)
        #expect(rig.view.qrOverlay.badges.isEmpty)
    }

    @Test("the badges are by the decoration too, which makes the picture larger")
    func decoration() {
        let rig = make([first])
        let before = middle(of: rig.view.qrOverlay.badges[0])

        rig.state.setDecorated(true)
        rig.view.layoutSubtreeIfNeeded()

        let after = middle(of: rig.view.qrOverlay.badges[0])
        #expect(closeEnough(after, expectedMiddle(of: first.rect, in: rig)))
        // The decoration has margins, so the picture is not where it was.
        #expect(!closeEnough(before, after, within: 0.5) || rig.state.frame.minX == 0)
    }

    // MARK: The crop tool

    @Test("the crop tool takes the badges away while it is on, and a card that was kept with them")
    func cropToolHidesThem() {
        let rig = make([first])
        let overlay = rig.view.qrOverlay
        overlay.badges[0].onPress?()
        #expect(overlay.hover.isPinned)
        #expect(!overlay.isHidden)

        rig.state.selectTool(.crop)

        #expect(overlay.isHidden)
        #expect(!overlay.hover.isPinned)

        rig.state.selectTool(.select)
        #expect(!overlay.isHidden)
        #expect(overlay.badges.count == 1)
    }

    // MARK: The mouse

    @Test("the pointer is the arrow over a badge, whatever the tool: the canvas asks the overlay")
    func canvasAsksTheOverlay() throws {
        let rig = make([first])
        rig.state.selectTool(.pen)
        let canvas = try #require(rig.view.scrollView.documentView as? EditorCanvasView)
        let layer = try #require(canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        let overlay = rig.view.qrOverlay
        let badge = overlay.badges[0]

        func moved(to point: CGPoint) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: overlay.convert(point, to: nil),
                    modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                    eventNumber: 0, clickCount: 0, pressure: 0))
        }

        let onBadge = try moved(to: CGPoint(x: badge.frame.midX, y: badge.frame.midY))
        #expect(layer.cursor(for: onBadge) == .arrow)
        // Beside it, on the picture, the pen has its own.
        let beside = try moved(to: CGPoint(x: badge.frame.maxX + 60, y: badge.frame.midY))
        #expect(layer.cursor(for: beside) != .arrow)
    }

    // MARK: A press on the card, with events that go the whole way

    /// A text that is long enough for its card to grow when it is shown all.
    private let long = QRCode(
        payload: QRPayload(
            decoded: String(repeating: "SnapFlare finds the QR codes in a screenshot. ", count: 12)),
        rect: CGRect(x: 100, y: 100, width: 120, height: 120))

    /// The editor in a window that is out of sight, so that what is pressed goes where the system
    /// takes it: to what is hit, and up the chain of responders from there, with the monitors of
    /// the application looking on.
    private func inAWindow(_ rig: Rig) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 848, height: 600),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = rig.view
        window.orderFrontRegardless()
        settle(rig)
        return window
    }

    /// Lets the views that are SwiftUI have their sizes, and the overlay work what they are out.
    private func settle(_ rig: Rig) {
        for _ in 0..<6 {
            rig.view.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.03))
        }
    }

    /// A press, a drag or a release at `point` of the overlay.
    private func send(
        _ type: NSEvent.EventType, at point: CGPoint, in rig: Rig, of window: NSWindow
    ) {
        let event = NSEvent.mouseEvent(
            with: type, location: rig.view.qrOverlay.convert(point, to: nil), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        if let event {
            NSApp.sendEvent(event)
        } else {
            Issue.record("a mouse event at \(point) could not be made")
        }
    }

    /// The card of the first code, up from the pointer's staying on its badge, and shown all.
    private func shownCard(
        of rig: Rig, clock: ManualScheduler
    ) throws -> (card: NSView, folded: CGRect) {
        let overlay = rig.view.qrOverlay
        overlay.badges[0].onHover?(true)
        clock.advance(by: QRCodeHover.showDelay + 0.01)
        settle(rig)
        let card = try #require(overlay.card)
        let folded = card.frame
        try #require(overlay.cardModel).isExpanded = true
        settle(rig)
        return (card, folded)
    }

    @Test("every spot of a card that is shown all is the card's, and the canvas gets none")
    func shownCardTakesItsWholeArea() throws {
        let clock = ManualScheduler()
        let rig = make([long], scheduler: clock)
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        let overlay = rig.view.qrOverlay
        let (card, folded) = try shownCard(of: rig, clock: clock)
        let shown = card.frame
        #expect(shown.height > folded.height, "it has grown: \(folded) \(shown)")

        // A press on the words is taken by the text of SwiftUI, which then waits for the mouse in
        // a loop of its own and does not come back to a test: so the spots are asked for, and not
        // pressed. What is under a spot is what a press on it reaches.
        for column in 0..<8 {
            for row in 0..<12 {
                let spot = CGPoint(
                    x: shown.minX + shown.width * (CGFloat(column) + 0.5) / 8,
                    y: shown.minY + shown.height * (CGFloat(row) + 0.5) / 12)
                let asked = rig.view.superview.map { overlay.convert(spot, to: $0) } ?? spot
                let hit = rig.view.hitTest(asked)
                #expect(
                    hit != nil && hit?.isDescendant(of: card) == true,
                    "the card is not what is under \(spot): \(String(describing: hit))")
            }
        }
    }

    @Test("a press on the card where no button is keeps it, and draws nothing on the canvas")
    func pressOnTheCard() throws {
        for tool in [EditorTool.pen, .arrow, .rectangle, .select] {
            let clock = ManualScheduler()
            let rig = make([long], scheduler: clock)
            rig.state.selectTool(tool)
            let window = inAWindow(rig)
            defer { window.orderOut(nil) }
            let overlay = rig.view.qrOverlay
            let (card, _) = try shownCard(of: rig, clock: clock)
            #expect(!overlay.hover.isPinned, "up from hovering only: \(tool)")
            let frame = card.frame
            // A spot where there is no button and no word: a little under the card's top edge.
            let spot = CGPoint(x: frame.midX, y: frame.minY + 3)
            let drag = CGPoint(x: spot.x + 40, y: spot.y + 30)

            send(.leftMouseDown, at: spot, in: rig, of: window)
            send(.leftMouseDragged, at: drag, in: rig, of: window)
            send(.leftMouseUp, at: drag, in: rig, of: window)
            settle(rig)

            #expect(rig.state.annotations.isEmpty, "nothing was drawn: \(tool)")
            #expect(rig.state.draft == nil, "\(tool)")
            #expect(overlay.hover.isPinned, "the press keeps the card: \(tool)")
            // The pointer goes, and the time for a card to go passes: this one was pressed.
            overlay.hover.cardExited()
            overlay.hover.badgeExited(0)
            clock.advance(by: QRCodeHover.hideDelay + 5)
            #expect(overlay.card === card, "the card is still up: \(tool)")
            #expect(card.frame == frame, "and has not moved by itself: \(tool)")
        }
    }
}
