import AppKit
import Testing

@testable import SnapFlare

/// What fills the content of the editor window, in no window: where the two bars and the
/// canvas go, and that the canvas follows the size of the window. How it looks is for the
/// previews of the bars and of the canvas, and how the window itself behaves for the L4 steps.
@MainActor
@Suite("EditorContentView")
struct EditorContentViewTests {
    /// - Parameters:
    ///   - auto: The automatic mosaic of the editor, made for the state; by default one that
    ///     finds nothing.
    ///   - picture: What the picture is, at the size of `image`; by default red on the left half
    ///     and blue on the right, which is dark.
    ///   - panelOpen: Whether the panel of the decoration is out when the window is made.
    ///   - scheduler: What tells the delays of the panel; by default a clock that is moved by hand.
    ///   - reduceMotion: Whether the system is asked for less motion, which puts the panel where
    ///     it goes at once; by default it is, so that a test does not wait for a slide.
    private func make(
        image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 628),
        auto: (EditorState) -> AutoMosaic = { AutoMosaic(state: $0, detect: { [] }) },
        picture: ((Int, Int) -> CGImage)? = nil, panelOpen: Bool = false,
        scheduler: any Scheduler = ManualScheduler(), reduceMotion: Bool = true
    ) -> (view: EditorContentView, state: EditorState) {
        let state = EditorState(
            imageSize: image,
            viewport: CGSize(width: content.width, height: content.height - 80))
        if panelOpen { state.setDecorationPanel(open: true) }
        let width = Int(image.width)
        let height = Int(image.height)
        let shot = Shot(
            image: picture?(width, height) ?? TestImages.redBlue(width: width, height: height),
            scale: 1)
        let view = EditorContentView(
            shot: shot, state: state, auto: auto(state), onSave: {}, onCopy: {},
            scheduler: scheduler, reduceMotion: { reduceMotion })
        view.frame = CGRect(origin: .zero, size: content)
        view.layoutSubtreeIfNeeded()
        return (view, state)
    }

    /// The same, in a window that is never shown, for what only a view in a window has: the
    /// responder that has the keyboard, the mouse in the coordinates of the window, the slide.
    private func makeWindowed(
        content: CGSize = CGSize(width: 848, height: 628), panelOpen: Bool = false,
        scheduler: any Scheduler = ManualScheduler(), reduceMotion: Bool = true
    ) -> (view: EditorContentView, state: EditorState, window: NSWindow) {
        _ = NSApplication.shared
        let (view, state) = make(
            content: content, panelOpen: panelOpen, scheduler: scheduler,
            reduceMotion: reduceMotion)
        let window = NSWindow(
            contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        return (view, state, window)
    }

    @Test("the main bar is on top, the attribute bar under it, and the canvas has the rest")
    func layout() {
        let (view, _) = make()

        // The view is not flipped: the top of the window is its largest y.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 584, width: 848, height: 44))
        #expect(view.attributeBar.frame == CGRect(x: 0, y: 548, width: 848, height: 36))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("a larger window makes the bars wider and the canvas larger, never the bars higher")
    func resizing() {
        let (view, _) = make()

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.mainBar.frame == CGRect(x: 0, y: 856, width: 1200, height: 44))
        #expect(view.attributeBar.frame == CGRect(x: 0, y: 820, width: 1200, height: 36))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 1200, height: 820))
    }

    @Test("at the smallest window the bars still have their height")
    func smallest() {
        // The main bar asks for 720 points in this process with its ten tools, in English (the
        // application needs 16 less): the narrowest window, 736, has the room for it.
        let size = EditorGeometry.minimumContentSize
        let (view, _) = make(content: size)

        #expect(view.mainBar.frame.height == 44)
        #expect(view.attributeBar.frame.height == 36)
        #expect(
            view.scrollView.frame
                == CGRect(x: 0, y: 0, width: size.width, height: size.height - 80))
    }

    @Test("the canvas is in the scroll view, and the scroll view is the one of the editor")
    func canvas() {
        let (view, _) = make()

        #expect(view.scrollView.documentView is EditorCanvasView)
        #expect(view.scrollView.contentView is EditorClipView)
    }

    @Test("the overlay of the automatic mosaic covers the canvas, over it, and not the bars")
    func overlayCoversTheCanvas() {
        let (view, _) = make()

        #expect(view.overlay.frame == view.scrollView.frame)
        let order = view.subviews
        #expect(order.firstIndex(of: view.overlay)! > order.firstIndex(of: view.cropOverlay)!)
        #expect(order.firstIndex(of: view.cropOverlay)! > order.firstIndex(of: view.scrollView)!)
        #expect(view.overlay.frame.maxY == view.attributeBar.frame.minY)

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.overlay.frame == view.scrollView.frame)
        #expect(view.overlay.frame == CGRect(x: 0, y: 0, width: 1200, height: 820))
    }

    @Test(
        "the veil dims the picture as much as the picture calls for: not a dark one, and a light one as much as can be"
    )
    func veilDimFollowsThePicture() {
        let dark = make()
        #expect(dark.view.overlay.veil.dim == .none)

        let light = make(picture: { width, height in
            TestImages.flat(width: width, height: height, red: 1, green: 1, blue: 1)
        })
        #expect(light.view.overlay.veil.dim.amount > AutoMosaicVeilDim.maximum - 0.005)
    }

    @Test(
        "with the veil on, the mouse goes through to the canvas, and only the Stop button is the overlay's"
    )
    func veilLetsTheMouseThrough() async throws {
        let gate = DetectionGate()
        let sleeper = ManualSleeper()
        var made: AutoMosaic?
        let (view, _) = make { state in
            let auto = AutoMosaic(
                state: state, detect: { try await gate.detect() },
                sleep: { await sleeper.sleep($0) })
            made = auto
            return auto
        }
        let auto = try #require(made)
        defer {
            auto.cancel()
            gate.releaseAll()
            sleeper.finishAll()
        }
        auto.buttonTapped()
        await gate.untilCalled(1)
        await sleeper.untilSleeping(1)
        let timer = try #require(auto.veilTimer)
        sleeper.finishAll()
        await timer.value
        #expect(auto.isVeilShown)
        #expect(!view.overlay.veil.isHidden)
        view.layoutSubtreeIfNeeded()

        let canvasPoint = CGPoint(x: view.scrollView.frame.midX, y: view.scrollView.frame.midY)
        let hit = try #require(view.hitTest(canvasPoint))
        #expect(hit.isDescendant(of: view.scrollView))
        #expect(!hit.isDescendant(of: view.overlay))

        let stop = view.overlay.capsule.stopButton
        let stopPoint = view.convert(CGPoint(x: stop.bounds.midX, y: stop.bounds.midY), from: stop)
        #expect(view.hitTest(stopPoint) === stop)
    }

    @Test(
        "over the capsule the pointer is the arrow, with a pen in hand; elsewhere it is the pen's")
    func pointerOverTheCapsule() async throws {
        let gate = DetectionGate()
        let sleeper = ManualSleeper()
        var made: AutoMosaic?
        let (view, state) = make { state in
            let auto = AutoMosaic(
                state: state, detect: { try await gate.detect() },
                sleep: { await sleeper.sleep($0) })
            made = auto
            return auto
        }
        let auto = try #require(made)
        defer {
            auto.cancel()
            gate.releaseAll()
            sleeper.finishAll()
        }
        state.selectTool(.pen)
        let canvas = try #require(view.scrollView.documentView as? EditorCanvasView)
        let layer = try #require(canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        func event(at point: CGPoint) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        }

        let capsule = view.overlay.capsule
        func onTheCapsule() -> CGPoint {
            view.convert(CGPoint(x: capsule.bounds.midX, y: capsule.bounds.midY), from: capsule)
        }
        let onTheCanvas = CGPoint(x: view.scrollView.frame.midX, y: view.scrollView.frame.midY)

        // No detection: the capsule is not there, and the pointer is the pen's over its place.
        view.layoutSubtreeIfNeeded()
        #expect(try layer.cursor(for: event(at: onTheCapsule())) != .arrow)

        auto.buttonTapped()
        await gate.untilCalled(1)
        await sleeper.untilSleeping(1)
        let timer = try #require(auto.veilTimer)
        sleeper.finishAll()
        await timer.value
        #expect(!capsule.isHidden)
        view.layoutSubtreeIfNeeded()

        #expect(try layer.cursor(for: event(at: onTheCapsule())) == .arrow)
        #expect(try layer.cursor(for: event(at: onTheCanvas)) != .arrow)
    }

    @Test("the zoom that fits follows the size of the window")
    func zoomFollowsTheWindow() {
        let (view, state) = make()
        // 848 × 548 is the whole canvas of the image: it fits at 100%.
        #expect(state.zoom.scale == 1)

        view.setFrameSize(CGSize(width: 600, height: 400))
        view.layoutSubtreeIfNeeded()

        // The canvas has 600 × 320 now, and the height decides: 320 ÷ 548.
        #expect(state.zoom.scale == 0.5839)
        #expect(view.scrollView.magnification == 0.5839)
    }

    // MARK: The panel of the decoration and its tab

    /// A move of the mouse to `point` of `view`, as the window of the view tells it.
    private func moved(_ view: NSView, to point: CGPoint) throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .mouseMoved, location: view.convert(point, to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0,
                pressure: 0))
    }

    private func center(of view: NSView) -> CGPoint {
        CGPoint(x: view.frame.midX, y: view.frame.midY)
    }

    /// Waits, in turns of the main thread, until `condition` is so. The limit is long on purpose:
    /// in a run of all the tests the main thread is the busiest place there is, and a turn of it
    /// can be a while in coming.
    private func wait(until condition: () -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(60)
        while !condition(), Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    /// Runs the run loop, which is what the system's animations and SwiftUI's updates go by, until
    /// `condition` is so or `seconds` have passed.
    private func spin(for seconds: TimeInterval = 20, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
        return condition()
    }

    @Test("the panel is away until it is called, with only its tab at the right edge of the canvas")
    func panelAway() {
        let (view, _) = make()

        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 848, y: 0, width: 264, height: 548))
        #expect(!view.decorationTab.isHidden)
        #expect(view.decorationTab.frame == CGRect(x: 826, y: 242, width: 22, height: 64))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("a panel that comes out lies over the canvas, which keeps its size and its zoom")
    func panelLiesOverTheCanvas() {
        let (view, state) = make()

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()

        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        #expect(view.decorationTab.frame == CGRect(x: 562, y: 242, width: 22, height: 64))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
        #expect(state.zoom.scale == 1)
        #expect(view.scrollView.magnification == 1)
        // The bars have the whole width: the panel starts under them.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 584, width: 848, height: 44))
        #expect(view.attributeBar.frame == CGRect(x: 0, y: 548, width: 848, height: 36))
        // What is over the canvas is over the canvas, and the panel and the tab are over all.
        #expect(view.overlay.frame == view.scrollView.frame)
        #expect(view.cropOverlay.frame == view.scrollView.frame)
        let order = view.subviews
        #expect(order.firstIndex(of: view.decorationPanel)! > order.firstIndex(of: view.overlay)!)
        #expect(
            order.firstIndex(of: view.decorationTab)! > order.firstIndex(of: view.decorationPanel)!)
    }

    @Test("a window that is made with the panel out has it, and it is not kept")
    func panelOutAtTheStart() {
        let (view, _) = make(panelOpen: true)

        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
        #expect(!view.reveal.isKept)
    }

    @Test("a panel that goes back leaves its tab at the edge, and no view of its own")
    func panelGoesBack() {
        let (view, state) = make(panelOpen: true)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        #expect(view.decorationTab.frame == CGRect(x: 826, y: 242, width: 22, height: 64))
    }

    @Test("the panel and its tab keep to the right edge of a larger window")
    func panelAndResizing() {
        let (view, _) = make(panelOpen: true)

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.frame == CGRect(x: 936, y: 0, width: 264, height: 820))
        #expect(view.decorationTab.frame == CGRect(x: 914, y: 378, width: 22, height: 64))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 1200, height: 820))
    }

    // MARK: Kept

    @Test("a panel that is kept has its column, and the zoom that fits follows the canvas")
    func keptPanelTakesItsColumn() {
        let (view, state) = make()
        #expect(state.zoom.scale == 1)

        state.setDecorationPanel(open: true)
        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()

        #expect(view.reveal.isKept)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 584, height: 548))
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        #expect(view.overlay.frame == view.scrollView.frame)
        // The canvas of the image is 848 wide and has 584 now: 584 ÷ 848, rounded down.
        #expect(state.zoom.scale == 0.6886)
        #expect(view.scrollView.magnification == 0.6886)

        // The bars keep the whole width.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 584, width: 848, height: 44))
        #expect(view.attributeBar.frame == CGRect(x: 0, y: 548, width: 848, height: 36))
    }

    @Test("a panel that is let go gives the column back, and the picture is as large as it was")
    func letGoPanelGivesTheColumnBack() {
        let (view, state) = make()
        state.setDecorationPanel(open: true)
        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()

        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()

        #expect(!view.reveal.isKept)
        #expect(view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
        #expect(state.zoom.scale == 1)
        #expect(view.scrollView.magnification == 1)
    }

    @Test("a zoom that is fixed stays when the panel is kept and let go")
    func fixedZoomStaysWithAKeptPanel() {
        let (view, state) = make()
        state.userZoomed(to: 0.5)
        view.layoutSubtreeIfNeeded()

        state.setDecorationPanel(open: true)
        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()
        #expect(state.zoom == .fixed(0.5))
        #expect(view.scrollView.magnification == 0.5)

        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()
        #expect(state.zoom == .fixed(0.5))
        #expect(view.scrollView.magnification == 0.5)
    }

    @Test("a kept panel and a larger window: the canvas takes what the panel does not")
    func keptPanelAndResizing() {
        let (view, _) = make(panelOpen: true)
        view.reveal.tabClicked()

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 936, height: 820))
        #expect(view.decorationPanel.frame == CGRect(x: 936, y: 0, width: 264, height: 820))
    }

    @Test("a kept panel that something else puts away is not kept any more")
    func keptPanelPutAwayByOthers() {
        let (view, state) = make()
        state.setDecorationPanel(open: true)
        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()
        #expect(view.reveal.isKept)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()

        #expect(!view.reveal.isKept)
        #expect(view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("a click on the tab, in its press area, keeps the panel, and the tab says so")
    func clickOnTheTab() throws {
        let (view, state, window) = makeWindowed()
        defer { withExtendedLifetime(window) {} }
        func area() throws -> PressAreaView {
            let deadline = Date().addingTimeInterval(3)
            while PressAreaTests.areas(in: view.decorationTab).isEmpty, Date() < deadline {
                view.decorationTab.layoutSubtreeIfNeeded()
                RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }
            return try #require(PressAreaTests.areas(in: view.decorationTab).first)
        }
        let locale = Locale(identifier: Locale.preferredLanguages.first ?? "en")
        _ = locale
        let before = try area().toolTip
        let press = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))

        try area().mouseDown(with: press)
        #expect(state.isDecorationPanelOpen)
        #expect(view.reveal.isKept)

        // SwiftUI has the new tab drawn and tells its tooltip a turn of the run loop later.
        let changed = spin(until: {
            view.decorationTab.layoutSubtreeIfNeeded()
            return (try? area().toolTip) != before
        })
        #expect(changed)

        try area().mouseDown(with: press)
        #expect(!state.isDecorationPanelOpen)
        #expect(!view.reveal.isKept)
    }

    // MARK: The crop tool

    @Test("the crop tool has no panel and no tab, and the canvas has the width again")
    func cropTakesThePanelAndTheTab() {
        let (view, state) = make()
        state.setDecorationPanel(open: true)
        view.reveal.tabClicked()
        view.layoutSubtreeIfNeeded()
        #expect(view.scrollView.frame.width == 584)

        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationTab.isHidden)
        #expect(!view.reveal.isKept)
        #expect(!view.reveal.isAvailable)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))

        // With another tool, the tab is back at the edge, and the panel is not out.
        state.selectTool(.arrow)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationTab.isHidden)
        #expect(view.reveal.isAvailable)
        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationTab.frame == CGRect(x: 826, y: 242, width: 22, height: 64))
    }

    @Test("a window that is made with the crop tool has no tab")
    func cropAtTheStart() {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 848, height: 548))
        state.selectTool(.crop)
        let view = EditorContentView(
            shot: Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1), state: state,
            auto: AutoMosaic(state: state, detect: { [] }), onSave: {}, onCopy: {},
            scheduler: ManualScheduler(), reduceMotion: { true })
        view.frame = CGRect(x: 0, y: 0, width: 848, height: 628)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationTab.isHidden)
        #expect(!view.reveal.isAvailable)
    }

    // MARK: The mouse

    @Test("what the tab and the panel cover is theirs, and the canvas has the rest")
    func hitTesting() throws {
        let (view, state) = make()
        let onTab = center(of: view.decorationTab)
        let inCanvas = CGPoint(x: 100, y: 20)

        // Away: the tab is the tab's, and where the panel will be is the canvas's.
        let tab = try #require(view.hitTest(onTab))
        #expect(tab.isDescendant(of: view.decorationTab))
        let canvas = try #require(view.hitTest(CGPoint(x: 700, y: 20)))
        #expect(canvas.isDescendant(of: view.scrollView))

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        let tabOut = try #require(view.hitTest(center(of: view.decorationTab)))
        #expect(tabOut.isDescendant(of: view.decorationTab))
        let panel = try #require(view.hitTest(CGPoint(x: view.decorationPanel.frame.midX, y: 20)))
        #expect(panel.isDescendant(of: view.decorationPanel))
        let beside = try #require(view.hitTest(inCanvas))
        #expect(beside.isDescendant(of: view.scrollView))
        let leftOfTab = try #require(view.hitTest(CGPoint(x: 540, y: 274)))
        #expect(leftOfTab.isDescendant(of: view.scrollView))

        // With the crop tool, the tab is not there: the point is the canvas's.
        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()
        let cropped = try #require(view.hitTest(onTab))
        #expect(!cropped.isDescendant(of: view.decorationTab))
        #expect(!cropped.isDescendant(of: view.decorationPanel))
    }

    @Test("over the tab and the panel the pointer is the arrow, with a pen in hand")
    func pointerOverThePanel() throws {
        let (view, state) = make()
        state.selectTool(.pen)
        let canvas = try #require(view.scrollView.documentView as? EditorCanvasView)
        let layer = try #require(canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        func event(at point: CGPoint) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        }
        let inCanvas = CGPoint(x: 100, y: 100)
        let inPanelPlace = CGPoint(x: 700, y: 100)

        #expect(try layer.cursor(for: event(at: center(of: view.decorationTab))) == .arrow)
        #expect(try layer.cursor(for: event(at: inCanvas)) != .arrow)
        // The panel is not there yet: the pen is the pointer where it will be.
        #expect(try layer.cursor(for: event(at: inPanelPlace)) != .arrow)

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(try layer.cursor(for: event(at: center(of: view.decorationTab))) == .arrow)
        #expect(try layer.cursor(for: event(at: inPanelPlace)) == .arrow)
        #expect(try layer.cursor(for: event(at: inCanvas)) != .arrow)
    }

    // MARK: The pointer brings the panel

    @Test("the pointer on the tab brings the panel out, and away from both it goes back")
    func pointerBringsThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        try view.mouseMoved(with: moved(view, to: center(of: view.decorationTab)))
        scheduler.advance(by: EdgeReveal.showDelay - 0.01)
        #expect(!state.isDecorationPanelOpen)
        scheduler.advance(by: 0.01)
        #expect(state.isDecorationPanelOpen)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.frame.minX == 584)
        // Only the panel over the canvas: it is not a column.
        #expect(view.scrollView.frame.width == 848)

        // The pointer goes from the tab to the panel, and rests there.
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 700, y: 100)))
        scheduler.advance(by: 60)
        #expect(state.isDecorationPanelOpen)

        // It goes out of the panel, to the canvas.
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 100, y: 100)))
        scheduler.advance(by: EdgeReveal.hideDelay - 0.01)
        #expect(state.isDecorationPanelOpen)
        scheduler.advance(by: 0.01)
        #expect(!state.isDecorationPanelOpen)
        #expect(!view.reveal.isKept)
    }

    @Test("a pointer that moves about the canvas does not bring the panel")
    func canvasDoesNotBringThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        for x in stride(from: 20.0, to: 800.0, by: 40) {
            try view.mouseMoved(with: moved(view, to: CGPoint(x: x, y: 274)))
        }
        scheduler.advance(by: 60)

        #expect(!state.isDecorationPanelOpen)
        #expect(scheduler.pending == 0)
    }

    @Test("a pointer that leaves the window goes away from the panel as well")
    func pointerLeavesTheWindow() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try view.mouseMoved(with: moved(view, to: center(of: view.decorationTab)))
        scheduler.advance(by: EdgeReveal.showDelay)
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 700, y: 100)))
        #expect(state.isDecorationPanelOpen)

        view.mouseExited(with: try moved(view, to: CGPoint(x: 5000, y: 100)))
        scheduler.advance(by: EdgeReveal.hideDelay)

        #expect(!state.isDecorationPanelOpen)
    }

    @Test("a window that is no longer the one in front takes the pointer away from the panel")
    func windowLosesTheKey() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try view.mouseMoved(with: moved(view, to: center(of: view.decorationTab)))
        scheduler.advance(by: EdgeReveal.showDelay)
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 700, y: 100)))
        #expect(state.isDecorationPanelOpen)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        scheduler.advance(by: EdgeReveal.hideDelay)

        #expect(!state.isDecorationPanelOpen)
    }

    @Test("the view asks for the moves of the mouse over all of its area, while its window is key")
    func trackingArea() throws {
        let (view, _, window) = makeWindowed()
        defer { withExtendedLifetime(window) {} }
        view.updateTrackingAreas()

        let area = try #require(view.trackingAreas.first)
        #expect(view.trackingAreas.count == 1)
        #expect(area.owner === view)
        #expect(
            area.options == [
                .mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect,
            ]
        )
    }

    @Test("what the user types in the panel is not taken away when the pointer leaves")
    func typingHoldsThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try view.mouseMoved(with: moved(view, to: center(of: view.decorationTab)))
        scheduler.advance(by: EdgeReveal.showDelay)
        view.layoutSubtreeIfNeeded()
        let field = NSTextField(frame: CGRect(x: 10, y: 10, width: 80, height: 22))
        view.decorationPanel.addSubview(field)
        #expect(window.makeFirstResponder(field))
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 700, y: 100)))

        try view.mouseMoved(with: moved(view, to: CGPoint(x: 100, y: 100)))
        scheduler.advance(by: EdgeReveal.hideDelay * 5)
        #expect(state.isDecorationPanelOpen)

        window.makeFirstResponder(nil)
        scheduler.advance(by: EdgeReveal.hideDelay)
        #expect(!state.isDecorationPanelOpen)
    }

    @Test("a panel that is put away takes the keyboard from its field at once, not when it is gone")
    func hidingTheFieldResignsIt() {
        // With motion, the panel is still there while it slides back: the field must not be.
        let (view, state, window) = makeWindowed(panelOpen: true, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }
        let field = NSTextField(frame: CGRect(x: 10, y: 10, width: 80, height: 22))
        view.decorationPanel.addSubview(field)
        #expect(window.makeFirstResponder(field))
        #expect(view.isPanelHeld)

        state.setDecorationPanel(open: false)

        #expect(!view.decorationPanel.isHidden)
        #expect(!view.isPanelHeld)
        #expect(window.firstResponder === window)
    }

    // MARK: The slide

    @Test("with motion, the panel slides out of the edge and back, and is hidden when it is back")
    func slides() async throws {
        // The one test that goes by the system's animation and the clock of the application.
        let (view, state, window) = makeWindowed(scheduler: MainScheduler(), reduceMotion: false)
        defer { withExtendedLifetime(window) {} }

        state.setDecorationPanel(open: true)
        // It is on its way: it is there to be seen, and not yet where it goes.
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX > 584)
        let arrived = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.decorationPanel.frame.minX == 584
        })
        #expect(arrived)
        #expect(view.scrollView.frame.width == 848)

        state.setDecorationPanel(open: false)
        let gone = try await wait(until: {
            view.layoutSubtreeIfNeeded()
            return view.decorationPanel.isHidden && view.decorationPanel.frame.minX >= 847
        })
        #expect(gone)
    }

    @Test("a panel on its way back is hidden when the slide back is over, and not before")
    func hiddenWhenItIsBack() {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }
        state.setDecorationPanel(open: true)
        scheduler.advance(by: 60)
        // Nothing hides a panel that is out.
        #expect(!view.decorationPanel.isHidden)

        state.setDecorationPanel(open: false)
        #expect(!view.decorationPanel.isHidden)
        scheduler.advance(by: EditorContentView.slideBackDuration - 0.001)
        #expect(!view.decorationPanel.isHidden)
        scheduler.advance(by: 0.001)
        #expect(view.decorationPanel.isHidden)
    }

    @Test("a panel that is called out again on its way back is out in the end, and not hidden")
    func calledOutAgainOnTheWayBack() {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }
        state.setDecorationPanel(open: true)

        state.setDecorationPanel(open: false)
        scheduler.advance(by: EditorContentView.slideBackDuration / 2)
        state.setDecorationPanel(open: true)
        // Longer than the way back takes: what would hide the panel has had its time.
        scheduler.advance(by: 60)

        #expect(!view.decorationPanel.isHidden)
        #expect(state.isDecorationPanelOpen)
        #expect(scheduler.pending == 0)
    }

    @Test("a panel that goes back twice is hidden when the second slide back is over")
    func goingBackTwice() {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }
        state.setDecorationPanel(open: true)
        state.setDecorationPanel(open: false)
        scheduler.advance(by: 0.1)
        state.setDecorationPanel(open: true)
        scheduler.advance(by: 0.1)
        state.setDecorationPanel(open: false)

        // What was asked for at the first time is not what hides the panel.
        scheduler.advance(by: EditorContentView.slideBackDuration - 0.001)
        #expect(!view.decorationPanel.isHidden)
        scheduler.advance(by: 0.001)
        #expect(view.decorationPanel.isHidden)
    }

    @Test("with less motion asked for, the panel is where it goes at once, in a window as well")
    func lessMotion() {
        let (view, state, window) = makeWindowed(reduceMotion: true)
        defer { withExtendedLifetime(window) {} }

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 584)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
    }

    @Test("with no window to show it, the panel is where it goes at once")
    func withoutAWindow() {
        let scheduler = ManualScheduler()
        let (view, state) = make(scheduler: scheduler, reduceMotion: false)

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 584)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        // Nothing is left to hide it later.
        #expect(scheduler.pending == 0)
    }
}
