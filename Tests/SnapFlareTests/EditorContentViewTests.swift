import AppKit
import Testing

@testable import SnapFlare

/// What fills the content of the editor window, in no window: where the bar and the canvas go,
/// and that the canvas follows the size of the window. How it looks is for the previews of the
/// bar and of the canvas, and how the window itself behaves for the L4 steps.
@MainActor
@Suite("EditorContentView", MainActorWorkload())
struct EditorContentViewTests {
    /// - Parameters:
    ///   - auto: The automatic mosaic of the editor, made for the state; by default one that
    ///     finds nothing.
    ///   - picture: What the picture is, at the size of `image`; by default red on the left half
    ///     and blue on the right, which is dark.
    ///   - panelOpen: Whether the panel of the decoration is out when the window is made.
    ///   - picker: What takes the place of the open panel of the system.
    ///   - memory: Where the state remembers what it is told to, if anywhere.
    ///   - customImageLoad: How the state reads the file that is chosen in the open panel; by
    ///     default one that finds no picture in it.
    ///   - scheduler: What tells the delays of the panel; by default a clock that is moved by hand.
    ///   - reduceMotion: Whether the system is asked for less motion, which puts the panel where
    ///     it goes at once; by default it is, so that a test does not wait for a slide.
    private func make(
        image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 600),
        auto: (EditorState) -> AutoMosaic = { AutoMosaic(state: $0, detect: { [] }) },
        picture: ((Int, Int) -> CGImage)? = nil, panelOpen: Bool = false,
        picker: FakeImagePicker = FakeImagePicker(), memory: EditorStyleMemory? = nil,
        customImageLoad: @escaping CustomImageLoad = { _ in nil },
        scheduler: any Scheduler = ManualScheduler(), reduceMotion: Bool = true
    ) -> (view: EditorContentView, state: EditorState) {
        let state = EditorState(
            imageSize: image,
            viewport: CGSize(
                width: content.width, height: content.height - EditorChrome.standard.barHeight),
            memory: memory,
            customImageLoad: customImageLoad)
        if panelOpen { state.setDecorationPanel(open: true) }
        let width = Int(image.width)
        let height = Int(image.height)
        let shot = Shot(
            image: picture?(width, height) ?? TestImages.redBlue(width: width, height: height),
            scale: 1)
        let view = EditorContentView(
            shot: shot, state: state, auto: auto(state), onSave: {}, onCopy: {},
            imagePicker: picker, scheduler: scheduler, reduceMotion: { reduceMotion })
        view.frame = CGRect(origin: .zero, size: content)
        view.layoutSubtreeIfNeeded()
        return (view, state)
    }

    /// The same, in a window that is never shown, for what only a view in a window has: the
    /// responder that has the keyboard, the mouse in the coordinates of the window, the slide.
    private func makeWindowed(
        content: CGSize = CGSize(width: 848, height: 600), panelOpen: Bool = false,
        picker: FakeImagePicker = FakeImagePicker(), memory: EditorStyleMemory? = nil,
        customImageLoad: @escaping CustomImageLoad = { _ in nil },
        scheduler: any Scheduler = ManualScheduler(), reduceMotion: Bool = true
    ) -> (view: EditorContentView, state: EditorState, window: NSWindow) {
        _ = NSApplication.shared
        let (view, state) = make(
            content: content, panelOpen: panelOpen, picker: picker, memory: memory,
            customImageLoad: customImageLoad, scheduler: scheduler, reduceMotion: reduceMotion)
        let window = NSWindow(
            contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        return (view, state, window)
    }

    @Test("the bar is on top, as high as the system's bar, and the canvas has the rest")
    func layout() {
        let (view, _) = make()

        // The view is not flipped: the top of the window is its largest y.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 548, width: 848, height: 52))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("the view that the window is taken hold of by is behind the bar, and is as large")
    func dragViewIsBehindTheBar() {
        let (view, _) = make()

        #expect(view.barDrag.frame == view.mainBar.frame)
        let order = view.subviews
        #expect(order.firstIndex(of: view.barDrag)! < order.firstIndex(of: view.mainBar)!)
    }

    @Test("a higher bar takes the room from the canvas, not from the window")
    func higherBar() {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 1000, height: 548))
        let view = EditorContentView(
            shot: Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1), state: state,
            auto: AutoMosaic(state: state, detect: { [] }),
            chrome: EditorChrome(barHeight: 60, leadingInset: 100), onSave: {}, onCopy: {})
        view.frame = CGRect(x: 0, y: 0, width: 1000, height: 600)
        view.layoutSubtreeIfNeeded()

        #expect(view.mainBar.frame == CGRect(x: 0, y: 540, width: 1000, height: 60))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 1000, height: 540))
    }

    @Test("a larger window makes the bar wider and the canvas larger, never the bar higher")
    func resizing() {
        let (view, _) = make()

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.mainBar.frame == CGRect(x: 0, y: 848, width: 1200, height: 52))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 1200, height: 848))
    }

    @Test("at the smallest window the bar still has its height")
    func smallest() {
        // The bar asks for less than the narrowest window has in this process, with its ten
        // tools, in English and in Chinese (`EditorBarsTests`).
        let size = EditorGeometry.minimumContentSize
        let (view, _) = make(content: size)

        #expect(view.mainBar.frame.height == 52)
        #expect(
            view.scrollView.frame
                == CGRect(x: 0, y: 0, width: size.width, height: size.height - 52))
    }

    @Test("the canvas is in the scroll view, and the scroll view is the one of the editor")
    func canvas() {
        let (view, _) = make()

        #expect(view.scrollView.documentView is EditorCanvasView)
        #expect(view.scrollView.contentView is EditorClipView)
    }

    @Test("the overlay of the automatic mosaic covers the canvas, over it, and not the bar")
    func overlayCoversTheCanvas() {
        let (view, _) = make()

        #expect(view.overlay.frame == view.scrollView.frame)
        let order = view.subviews
        #expect(order.firstIndex(of: view.overlay)! > order.firstIndex(of: view.cropOverlay)!)
        #expect(order.firstIndex(of: view.cropOverlay)! > order.firstIndex(of: view.scrollView)!)
        #expect(view.overlay.frame.maxY == view.mainBar.frame.minY)

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.overlay.frame == view.scrollView.frame)
        #expect(view.overlay.frame == CGRect(x: 0, y: 0, width: 1200, height: 848))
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

        // The canvas has 600 × 348 now, and the height decides: 348 ÷ 548.
        #expect(state.zoom.scale == 0.635)
        #expect(view.scrollView.magnification == 0.635)
    }

    // MARK: Where the buttons of the tools are

    @Test("the button of each tool has its place on the screen, in the order of the bar, inside it")
    func toolFramesOnTheScreen() throws {
        let (view, _, window) = makeWindowed()
        defer { withExtendedLifetime(window) {} }
        #expect(spin { view.frameOnScreen(of: .select) != nil })

        let bar = window.convertToScreen(view.convert(view.mainBar.frame, to: nil))
        var previous: CGRect?
        for tool in EditorTool.allCases {
            let frame = try #require(view.frameOnScreen(of: tool), "\(tool)")
            #expect(frame.size == CGSize(width: 28, height: 24), "\(tool)")
            #expect(bar.contains(frame), "\(tool)")
            #expect(abs(frame.midY - bar.midY) < 0.5, "\(tool)")
            if let previous { #expect(frame.minX > previous.maxX, "\(tool)") }
            previous = frame
        }
        // The first of them is after the room that the traffic lights have, and the zoom.
        let first = try #require(view.frameOnScreen(of: .select))
        #expect(first.minX - bar.minX >= EditorChrome.standard.leadingInset)
    }

    @Test("the place of a button is worked out from the top left of the bar, flipped or not")
    func localFrame() {
        let frame = CGRect(x: 10, y: 4, width: 28, height: 24)
        #expect(EditorContentView.local(frame, barHeight: 52, isFlipped: true) == frame)
        #expect(
            EditorContentView.local(frame, barHeight: 52, isFlipped: false)
                == CGRect(x: 10, y: 24, width: 28, height: 24))
    }

    @Test("a view that has left its window has no place for the buttons any more")
    func toolFramesAfterTheWindowIsGone() {
        let (view, _, window) = makeWindowed()
        defer { withExtendedLifetime(window) {} }
        #expect(spin { view.frameOnScreen(of: .select) != nil })

        window.contentView = NSView()

        #expect(view.window == nil)
        #expect(view.frameOnScreen(of: .select) == nil)
    }

    @Test("a view that is in no window has no place for the buttons")
    func toolFramesWithoutAWindow() {
        let (view, _) = make()
        #expect(view.frameOnScreen(of: .arrow) == nil)
    }

    @Test("the buttons are told of when the bar is laid out, and again only when they move")
    func toolFramesAreTold() {
        _ = NSApplication.shared
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 848, height: 548))
        let view = EditorContentView(
            shot: Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1), state: state,
            auto: AutoMosaic(state: state, detect: { [] }), onSave: {}, onCopy: {})
        var told = 0
        let subscription = view.toolFramesChanged.sink { told += 1 }
        defer { subscription.cancel() }
        #expect(view.frameOnScreen(of: .arrow) == nil)

        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 848, height: 600), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        #expect(spin { told > 0 })
        #expect(view.frameOnScreen(of: .arrow) != nil)

        // A wider window moves none of them: they are left of the middle.
        let before = told
        window.setContentSize(CGSize(width: 1000, height: 600))
        view.layoutSubtreeIfNeeded()
        _ = spin(for: 0.2) { false }
        #expect(told == before)
    }

    @Test("a click on a button of the bar is for the bar, and not for the view behind it")
    func buttonIsNotTheDragView() throws {
        let (view, _, window) = makeWindowed()
        defer { withExtendedLifetime(window) {} }
        #expect(spin { view.frameOnScreen(of: .select) != nil })

        let arrow = try #require(view.frameOnScreen(of: .arrow))
        let middle = CGRect(origin: CGPoint(x: arrow.midX, y: arrow.midY), size: .zero)
        let onTheButton = view.convert(window.convertFromScreen(middle).origin, from: nil)
        let hit = try #require(view.hitTest(onTheButton))
        #expect(hit !== view.barDrag)
        #expect(hit.isDescendant(of: view.mainBar))
    }

    // MARK: The panel of the decoration and its handle

    /// A move of the mouse to `point` of `view`, as the window of the view tells it.
    private func moved(_ view: NSView, to point: CGPoint) throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .mouseMoved, location: view.convert(point, to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0,
                pressure: 0))
    }

    private func mouseDown() throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    private func center(of view: NSView) -> CGPoint {
        CGPoint(x: view.frame.midX, y: view.frame.midY)
    }

    /// In the strip along the right edge of a window of 848 points, and half way down.
    private let atTheEdge = CGPoint(x: 843, y: 274)
    /// The middle of the lens, which is at the right edge of the window.
    private let lensAway = CGPoint(x: 835, y: 274)
    /// On the canvas, 13 points on the left of the panel that is out: where the middle of the lens
    /// was, when the handle was at the panel's side (PARKED, see `EditorContentView`).
    private let besidePanel = CGPoint(x: 571, y: 274)
    private let inThePanel = CGPoint(x: 700, y: 100)
    private let inTheCanvas = CGPoint(x: 100, y: 100)

    /// The pointer at the edge for as long as it takes the handle to come up.
    private func raiseHandle(
        _ view: EditorContentView, _ scheduler: ManualScheduler
    ) throws {
        try view.mouseMoved(with: moved(view, to: atTheEdge))
        scheduler.advance(by: EdgeReveal.showDelay)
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

    @Test(
        "the panel is away until it is called, with its handle at the right edge of the canvas, down"
    )
    func panelAway() {
        let (view, _) = make()

        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 848, y: 0, width: 264, height: 548))
        #expect(!view.edgeHandle.isHidden)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        #expect(!view.edgeHandle.isShown)
        #expect(!view.edgeHandle.isPanelOut)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("the handle is as high as the panel, from under the bar to the bottom of the window")
    func handleSpansTheEdge() {
        let (view, state) = make()

        #expect(view.edgeHandle.frame.minY == view.scrollView.frame.minY)
        #expect(view.edgeHandle.frame.maxY == view.mainBar.frame.minY)
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(view.edgeHandle.frame.minY == view.decorationPanel.frame.minY)
        #expect(view.edgeHandle.frame.maxY == view.decorationPanel.frame.maxY)
    }

    @Test("a panel that comes out lies over the canvas, which keeps its size and its zoom")
    func panelLiesOverTheCanvas() {
        let (view, state) = make()

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()

        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        // The handle is not on the left of the panel: the panel is a rectangle with no curve at
        // its side. The handle stays at the edge, under the panel, down.
        //
        // PARKED (handle beside the open panel): it was up on the left of the panel, with its
        // straight side on the panel's edge.
        // #expect(view.edgeHandle.frame == CGRect(x: 558, y: 0, width: 26, height: 548))
        // #expect(view.edgeHandle.isShown)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        #expect(!view.edgeHandle.isShown)
        #expect(view.edgeHandle.isPanelOut)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
        #expect(state.zoom.scale == 1)
        #expect(view.scrollView.magnification == 1)
        // The bar has the whole width: the panel starts under it.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 548, width: 848, height: 52))
        // What is over the canvas is over the canvas, and the panel is over all, the handle
        // included: a handle that is going down as the panel comes out is covered by it.
        #expect(view.overlay.frame == view.scrollView.frame)
        #expect(view.cropOverlay.frame == view.scrollView.frame)
        let order = view.subviews
        #expect(order.firstIndex(of: view.decorationPanel)! > order.firstIndex(of: view.overlay)!)
        #expect(
            order.firstIndex(of: view.decorationPanel)! > order.firstIndex(of: view.edgeHandle)!)
        // PARKED (handle beside the open panel): the handle was over the panel.
        // #expect(
        //     order.firstIndex(of: view.edgeHandle)! > order.firstIndex(of: view.decorationPanel)!)
    }

    @Test("a window that is made with the panel out has it, and the handle down at the edge")
    func panelOutAtTheStart() {
        let (view, _) = make(panelOpen: true)

        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        #expect(!view.edgeHandle.isShown)
        #expect(view.edgeHandle.isPanelOut)
        // PARKED (handle beside the open panel): it was up on the left of the panel.
        // #expect(view.edgeHandle.frame == CGRect(x: 558, y: 0, width: 26, height: 548))
        // #expect(view.edgeHandle.isShown)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("a panel that goes back leaves its handle down at the edge")
    func panelGoesBack() {
        let (view, state) = make(panelOpen: true)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        #expect(!view.edgeHandle.isShown)
        #expect(!view.edgeHandle.isPanelOut)
    }

    @Test("the panel and its handle keep to the right edge of a larger window")
    func panelAndResizing() {
        let (view, state) = make(panelOpen: true)

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.frame == CGRect(x: 936, y: 0, width: 264, height: 848))
        #expect(view.edgeHandle.frame == CGRect(x: 1174, y: 0, width: 26, height: 848))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 1200, height: 848))
        // PARKED (handle beside the open panel): it was on the left of the panel.
        // #expect(view.edgeHandle.frame == CGRect(x: 910, y: 0, width: 26, height: 848))

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(view.edgeHandle.frame == CGRect(x: 1174, y: 0, width: 26, height: 848))
    }

    // MARK: The crop tool

    @Test("the crop tool has no panel and no handle, and the canvas is as it was")
    func cropTakesThePanelAndTheHandle() {
        let (view, state) = make()
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.edgeHandle.isPanelOut)

        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.edgeHandle.isHidden)
        #expect(!view.edgeHandle.isShown)
        #expect(!view.reveal.isAvailable)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))

        // With another tool, the handle is back at the edge, down, and the panel is not out.
        state.selectTool(.arrow)
        view.layoutSubtreeIfNeeded()
        #expect(!view.edgeHandle.isHidden)
        #expect(!view.edgeHandle.isShown)
        #expect(view.reveal.isAvailable)
        #expect(view.decorationPanel.isHidden)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
    }

    @Test("the crop tool takes a handle that is up: it goes down, and the edge is the canvas's")
    func cropTakesTheHandleThatIsUp() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        #expect(view.edgeHandle.isShown)

        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()

        #expect(!view.edgeHandle.isShown)
        #expect(view.edgeHandle.isHidden)
        #expect(view.hitTest(lensAway) !== view.edgeHandle)
        // The pointer at the edge brings nothing up, however long it rests there.
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 846, y: 200)))
        scheduler.advance(by: 60)
        #expect(!view.edgeHandle.isShown)
    }

    @Test("a window that is made with the crop tool has no handle")
    func cropAtTheStart() {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 848, height: 548))
        state.selectTool(.crop)
        let view = EditorContentView(
            shot: Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1), state: state,
            auto: AutoMosaic(state: state, detect: { [] }), onSave: {}, onCopy: {},
            imagePicker: FakeImagePicker(), scheduler: ManualScheduler(), reduceMotion: { true })
        view.frame = CGRect(x: 0, y: 0, width: 848, height: 600)
        view.layoutSubtreeIfNeeded()

        #expect(view.edgeHandle.isHidden)
        #expect(!view.reveal.isAvailable)
    }

    // MARK: Where the pointer is

    @Test("with the handle down the edge is a strip of 12 points, and everything else is away")
    func zonesWithTheHandleDown() {
        let (view, _) = make()

        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 836.5, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 848, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 835.5, y: 274)) == .away)
        // The strip is as high as the canvas, and not as high as the window.
        #expect(view.zone(at: CGPoint(x: 847, y: 0.5)) == .edge)
        #expect(view.zone(at: CGPoint(x: 847, y: 547.5)) == .edge)
        #expect(view.zone(at: CGPoint(x: 847, y: 560)) == .away)
        #expect(view.zone(at: CGPoint(x: 847, y: 610)) == .away)
        #expect(view.zone(at: inTheCanvas) == .away)
        // Where the panel will be is the canvas's until it is out.
        #expect(view.zone(at: inThePanel) == .away)
    }

    @Test(
        "with the handle up the lens is the handle's, and the rest of the strip is still the edge")
    func zonesWithTheHandleUp() throws {
        let scheduler = ManualScheduler()
        let (view, _, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        #expect(view.reveal.isHandleRaised)

        #expect(view.zone(at: lensAway) == .handle)
        #expect(view.zone(at: CGPoint(x: 822.5, y: 274)) == .handle)
        // Above the middle the lens is thin: 5% of the way along it is 5 points deep, and the
        // strip is deeper.
        #expect(view.zone(at: CGPoint(x: 845, y: 520)) == .handle)
        #expect(view.zone(at: CGPoint(x: 838, y: 520)) == .edge)
        #expect(view.zone(at: CGPoint(x: 838, y: 5)) == .edge)
        #expect(view.zone(at: CGPoint(x: 821, y: 274)) == .away)
        #expect(view.zone(at: inTheCanvas) == .away)
    }

    @Test("with the panel out, the panel is what the pointer can be on, and no handle is beside it")
    func zonesWithThePanelOut() {
        let (view, _) = make(panelOpen: true)

        #expect(view.zone(at: inThePanel) == .panel)
        #expect(view.zone(at: CGPoint(x: 584, y: 274)) == .panel)
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .panel)
        // What was the lens of the handle on the left of the panel is the canvas's.
        #expect(view.zone(at: besidePanel) == .away)
        #expect(view.zone(at: CGPoint(x: 559, y: 274)) == .away)
        #expect(view.zone(at: CGPoint(x: 557, y: 274)) == .away)
        #expect(view.zone(at: CGPoint(x: 565, y: 5)) == .away)
        #expect(view.zone(at: inTheCanvas) == .away)
        // The strip at the edge is under the panel: it is not the edge's any more.
        #expect(view.zone(at: CGPoint(x: 845, y: 274)) == .panel)
        // PARKED (handle beside the open panel): the lens on the left of the panel was the
        // handle's.
        // #expect(view.zone(at: besidePanel) == .handle)
        // #expect(view.zone(at: CGPoint(x: 559, y: 274)) == .handle)
    }

    @Test("the zones are those of where the panel rests, whatever the slide is at")
    func zonesOnTheSlide() {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }

        state.setDecorationPanel(open: true)
        // Not a moment has gone by: the panel is still at the edge, and the pointer is on it.
        #expect(view.zone(at: inThePanel) == .panel)
        #expect(view.zone(at: besidePanel) == .away)

        state.setDecorationPanel(open: false)
        #expect(view.zone(at: inThePanel) == .away)
        #expect(view.zone(at: besidePanel) == .away)
    }

    @Test("with the crop tool nothing is the edge, the handle or the panel")
    func zonesWithTheCropTool() {
        let (view, state) = make()
        state.selectTool(.crop)

        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .away)
        #expect(view.zone(at: lensAway) == .away)
    }

    // MARK: The mouse

    @Test("what the handle and the panel cover is theirs, and the canvas has the rest")
    func hitTesting() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        // Away, with the handle down: the edge is the canvas's, and so is the place of the panel.
        let strip = try #require(view.hitTest(lensAway))
        #expect(strip.isDescendant(of: view.scrollView))
        let place = try #require(view.hitTest(inThePanel))
        #expect(place.isDescendant(of: view.scrollView))

        // With the handle up: the lens is the handle's, and what is in the frame of the handle
        // outside the lens is the canvas's.
        try raiseHandle(view, scheduler)
        #expect(view.hitTest(lensAway) === view.edgeHandle)
        let thin = try #require(view.hitTest(CGPoint(x: 823, y: 20)))
        #expect(thin.isDescendant(of: view.scrollView))

        // With the panel out: the panel covers the edge, and the handle that was up is under it
        // and down, so that the press is the panel's. Beside the panel is the canvas's, where the
        // lens of the handle used to be.
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        let covered = try #require(view.hitTest(lensAway))
        #expect(covered.isDescendant(of: view.decorationPanel))
        #expect(covered !== view.edgeHandle)
        let panel = try #require(view.hitTest(inThePanel))
        #expect(panel.isDescendant(of: view.decorationPanel))
        let beside = try #require(view.hitTest(inTheCanvas))
        #expect(beside.isDescendant(of: view.scrollView))
        let leftOfPanel = try #require(view.hitTest(besidePanel))
        #expect(leftOfPanel.isDescendant(of: view.scrollView))
        // PARKED (handle beside the open panel): the lens on the left of the panel was the
        // handle's.
        // #expect(view.hitTest(besidePanel) === view.edgeHandle)

        // With the crop tool, the handle is not there: the point is the canvas's.
        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()
        let cropped = try #require(view.hitTest(besidePanel))
        #expect(cropped !== view.edgeHandle)
        #expect(!cropped.isDescendant(of: view.decorationPanel))
    }

    @Test(
        "over the handle that is up and over the panel the pointer is the arrow, with a pen in hand"
    )
    func pointerOverThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        state.selectTool(.pen)
        let canvas = try #require(view.scrollView.documentView as? EditorCanvasView)
        let layer = try #require(canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        func event(at point: CGPoint) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        }

        // With the handle down it is not there: the pen is the pointer where it will be.
        #expect(try layer.cursor(for: event(at: lensAway)) != .arrow)
        #expect(try layer.cursor(for: event(at: inTheCanvas)) != .arrow)

        try raiseHandle(view, scheduler)
        #expect(try layer.cursor(for: event(at: lensAway)) == .arrow)
        // Where the lens is not, in the frame of the handle, the canvas has the pointer.
        #expect(try layer.cursor(for: event(at: CGPoint(x: 823, y: 20))) != .arrow)

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(try layer.cursor(for: event(at: inThePanel)) == .arrow)
        #expect(try layer.cursor(for: event(at: lensAway)) == .arrow)
        #expect(try layer.cursor(for: event(at: inTheCanvas)) != .arrow)
        // Beside the panel is the canvas's, where the lens of the handle used to be.
        #expect(try layer.cursor(for: event(at: besidePanel)) != .arrow)
        // PARKED (handle beside the open panel): the lens on the left of the panel had the arrow.
        // #expect(try layer.cursor(for: event(at: besidePanel)) == .arrow)
    }

    // MARK: The pointer brings the handle, and a click brings the panel

    @Test("the pointer at the edge brings the handle up, and not the panel")
    func pointerBringsTheHandle() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        try view.mouseMoved(with: moved(view, to: atTheEdge))
        scheduler.advance(by: EdgeReveal.showDelay - 0.01)
        #expect(!view.edgeHandle.isShown)
        scheduler.advance(by: 0.01)
        #expect(view.edgeHandle.isShown)
        #expect(!view.edgeHandle.isPanelOut)

        // It rests there, and nothing comes out.
        scheduler.advance(by: 60)
        #expect(!state.isDecorationPanelOpen)
        #expect(view.decorationPanel.isHidden)
    }

    @Test(
        "a click on the handle brings the panel out and the handle down, and the pointer leaving the panel takes the panel back"
    )
    func clickBringsThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)

        // The press is on the lens, which is the handle's, and the panel comes out.
        let target = try #require(view.hitTest(lensAway))
        #expect(target === view.edgeHandle)
        target.mouseDown(with: try mouseDown())
        #expect(state.isDecorationPanelOpen)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.frame.minX == 584)
        #expect(view.edgeHandle.isPanelOut)
        // The handle has done what it is for: it is down, under the panel, and not on its side.
        #expect(!view.edgeHandle.isShown)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        // Only the panel over the canvas: it is not a column.
        #expect(view.scrollView.frame.width == 848)

        // The pointer, where it pressed, is on the panel now, and rests there: the panel stays.
        try view.mouseMoved(with: moved(view, to: lensAway))
        try view.mouseMoved(with: moved(view, to: inThePanel))
        scheduler.advance(by: 60)
        #expect(state.isDecorationPanelOpen)
        #expect(!view.edgeHandle.isShown)

        // It goes out of the panel, to the canvas.
        try view.mouseMoved(with: moved(view, to: inTheCanvas))
        scheduler.advance(by: EdgeReveal.hideDelay - 0.01)
        #expect(state.isDecorationPanelOpen)
        scheduler.advance(by: 0.01)
        #expect(!state.isDecorationPanelOpen)
        view.layoutSubtreeIfNeeded()
        #expect(!view.edgeHandle.isShown)
        #expect(!view.edgeHandle.isPanelOut)
    }

    @Test("a pointer that leaves the panel for the place where its handle was takes the panel back")
    func leavingTowardsWhereTheHandleWas() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        view.edgeHandle.mouseDown(with: try mouseDown())
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: inThePanel))
        #expect(state.isDecorationPanelOpen)

        // Past the panel's left edge there is nothing of the handle's to rest on.
        try view.mouseMoved(with: moved(view, to: besidePanel))
        scheduler.advance(by: EdgeReveal.hideDelay)

        #expect(!state.isDecorationPanelOpen)
        #expect(!view.edgeHandle.isShown)
    }

    // PARKED (handle beside the open panel): a click on the handle that stood on the left of the
    // panel put the panel away. With the panel a rectangle and no handle beside it, the panel
    // goes when the pointer leaves it, and VoiceOver can still press the handle: see the test
    // below it.
    //
    // @Test("a click on the handle of a panel that is out puts the panel away, and the handle down")
    // func secondClickPutsThePanelAway() throws {
    //     let scheduler = ManualScheduler()
    //     let (view, state, window) = makeWindowed(scheduler: scheduler)
    //     defer { withExtendedLifetime(window) {} }
    //     try raiseHandle(view, scheduler)
    //     view.edgeHandle.mouseDown(with: try mouseDown())
    //     view.layoutSubtreeIfNeeded()
    //     try view.mouseMoved(with: moved(view, to: besidePanel))
    //     #expect(view.hitTest(besidePanel) === view.edgeHandle)
    //
    //     view.edgeHandle.mouseDown(with: try mouseDown())
    //
    //     #expect(!state.isDecorationPanelOpen)
    //     view.layoutSubtreeIfNeeded()
    //     #expect(view.decorationPanel.isHidden)
    //     #expect(!view.edgeHandle.isShown)
    //     #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
    // }

    @Test("VoiceOver pressing the handle of a panel that is out puts the panel away")
    func voiceOverPutsThePanelAway() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        // No pointer at the edge at all: the handle is down, and VoiceOver presses it.
        #expect(view.edgeHandle.accessibilityPerformPress())
        view.layoutSubtreeIfNeeded()
        #expect(state.isDecorationPanelOpen)
        #expect(view.edgeHandle.isAccessibilitySelected())
        #expect(!view.edgeHandle.isShown)

        #expect(view.edgeHandle.accessibilityPerformPress())

        #expect(!state.isDecorationPanelOpen)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.isHidden)
        #expect(!view.edgeHandle.isShown)
        #expect(!view.edgeHandle.isAccessibilitySelected())
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
    }

    @Test("a pointer that moves about the canvas does not bring the handle")
    func canvasDoesNotBringTheHandle() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        for x in stride(from: 20.0, to: 830.0, by: 40) {
            try view.mouseMoved(with: moved(view, to: CGPoint(x: x, y: 274)))
        }
        scheduler.advance(by: 60)

        #expect(!view.edgeHandle.isShown)
        #expect(!state.isDecorationPanelOpen)
        #expect(scheduler.pending == 0)
    }

    @Test("a pointer that passes along the bar above the edge does not bring the handle")
    func barDoesNotBringTheHandle() throws {
        let scheduler = ManualScheduler()
        let (view, _, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }

        for y in stride(from: 552.0, to: 600.0, by: 8) {
            try view.mouseMoved(with: moved(view, to: CGPoint(x: 845, y: y)))
        }
        scheduler.advance(by: 60)

        #expect(!view.edgeHandle.isShown)
        #expect(scheduler.pending == 0)
    }

    @Test("the pointer on the lens tints it, and off the lens, or out of the window, does not")
    func hoverTint() throws {
        let scheduler = ManualScheduler()
        let (view, _, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        #expect(!view.edgeHandle.isHovered)

        try view.mouseMoved(with: moved(view, to: lensAway))
        #expect(view.edgeHandle.isHovered)
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 838, y: 5)))
        #expect(!view.edgeHandle.isHovered)
        try view.mouseMoved(with: moved(view, to: lensAway))
        #expect(view.edgeHandle.isHovered)
        view.mouseExited(with: try moved(view, to: CGPoint(x: 5000, y: 100)))
        #expect(!view.edgeHandle.isHovered)

        // Down, it is no one's to tint.
        try view.mouseMoved(with: moved(view, to: lensAway))
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(!view.edgeHandle.isHovered)
    }

    @Test("a pointer that leaves the window goes away from the panel as well")
    func pointerLeavesTheWindow() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        view.edgeHandle.mouseDown(with: try mouseDown())
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: inThePanel))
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
        try raiseHandle(view, scheduler)
        view.edgeHandle.mouseDown(with: try mouseDown())
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: inThePanel))
        #expect(state.isDecorationPanelOpen)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        scheduler.advance(by: EdgeReveal.hideDelay)

        #expect(!state.isDecorationPanelOpen)
    }

    @Test("a handle that is up goes down when the window is no longer the one in front")
    func handleGoesDownWhenTheWindowLosesTheKey() throws {
        let scheduler = ManualScheduler()
        let (view, _, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        #expect(view.edgeHandle.isShown)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        scheduler.advance(by: EdgeReveal.hideDelay)

        #expect(!view.edgeHandle.isShown)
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

    // MARK: What holds the panel

    @Test("what the user types in the panel is not taken away when the pointer leaves")
    func typingHoldsThePanel() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        view.edgeHandle.mouseDown(with: try mouseDown())
        view.layoutSubtreeIfNeeded()
        let field = NSTextField(frame: CGRect(x: 10, y: 10, width: 80, height: 22))
        view.decorationPanel.addSubview(field)
        #expect(window.makeFirstResponder(field))
        try view.mouseMoved(with: moved(view, to: inThePanel))

        try view.mouseMoved(with: moved(view, to: inTheCanvas))
        scheduler.advance(by: EdgeReveal.hideDelay * 5)
        #expect(state.isDecorationPanelOpen)

        window.makeFirstResponder(nil)
        scheduler.advance(by: EdgeReveal.hideDelay)
        #expect(!state.isDecorationPanelOpen)
    }

    // PARKED (custom color entry): the test of the color panel that the custom swatch showed. It
    // goes with the entry that is commented out in `DecorationPanel`, `EditorState` and
    // `EditorContentView`; bring it back with it.
    //
    // @Test("a color that is being chosen holds the panel, which goes when the color panel is closed")
    // func colorPanelHoldsThePanel() throws {
    //     let scheduler = ManualScheduler()
    //     let picker = FakeColorPicker()
    //     let (view, state, window) = makeWindowed(picker: picker, scheduler: scheduler)
    //     defer { withExtendedLifetime(window) {} }
    //     try raiseHandle(view, scheduler)
    //     view.edgeHandle.mouseDown(with: try mouseDown())
    //     view.layoutSubtreeIfNeeded()
    //     try view.mouseMoved(with: moved(view, to: inThePanel))
    //     #expect(!view.isPanelHeld)
    //
    //     view.decorationPanel.rootView.pickCustomColor()
    //     #expect(view.isPanelHeld)
    //     // The color panel is the window in front now, and the pointer is not in this one.
    //     NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
    //     scheduler.advance(by: EdgeReveal.hideDelay * 10)
    //     #expect(state.isDecorationPanelOpen)
    //
    //     picker.isShowing = false
    //     #expect(!view.isPanelHeld)
    //     scheduler.advance(by: EdgeReveal.hideDelay)
    //     #expect(!state.isDecorationPanelOpen)
    // }

    @Test(
        "a picture that is being chosen holds the panel, which goes when the open panel is closed")
    func openPanelHoldsThePanel() throws {
        let scheduler = ManualScheduler()
        let picker = FakeImagePicker()
        let (view, state, window) = makeWindowed(picker: picker, scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        try raiseHandle(view, scheduler)
        view.edgeHandle.mouseDown(with: try mouseDown())
        view.layoutSubtreeIfNeeded()
        try view.mouseMoved(with: moved(view, to: inThePanel))
        #expect(!view.isPanelHeld)

        view.decorationPanel.rootView.content.pickCustomImage()
        #expect(view.isPanelHeld)
        // The open panel is a sheet, so this window is not the one in front, and the pointer is
        // not in it.
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        scheduler.advance(by: EdgeReveal.hideDelay * 10)
        #expect(state.isDecorationPanelOpen)

        picker.isShowing = false
        #expect(!view.isPanelHeld)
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

    // MARK: The picture of the user's own

    /// A file in `folder`, and its URL. What is in it is nothing a reader could use: the readers
    /// of these tests are stand-ins that answer for the URL.
    private func file(_ name: String, in folder: TemporaryFolder) throws -> URL {
        let url = folder.url.appendingPathComponent(name)
        try Data("a file that the reader of this test does not open".utf8).write(to: url)
        return url
    }

    @Test("the custom swatch asks the open panel for a picture, over the window of the panel")
    func customAsksForAPicture() {
        let picker = FakeImagePicker()
        let (view, state, window) = makeWindowed(picker: picker)
        defer { withExtendedLifetime(window) {} }

        view.decorationPanel.rootView.content.pickCustomImage()

        #expect(picker.shown.count == 1)
        #expect(picker.shown.first?.window === window)
        // No folder was remembered: the system puts the panel where it likes.
        #expect(picker.shown.first?.folder == nil)
        #expect(picker.isShowing)
        // Nothing is chosen by asking.
        #expect(state.decorationStyle == .standard)
    }

    @Test("the open panel starts in the folder that the last picture was chosen from")
    func customStartsInTheLastFolder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let folder = URL(fileURLWithPath: "/tmp/snapflare-last-folder", isDirectory: true)
        EditorStyleMemory(defaults: temporary.defaults).setCustomImageFolder(folder)
        let picker = FakeImagePicker()
        let (view, _) = make(
            picker: picker, memory: EditorStyleMemory(defaults: temporary.defaults))

        view.decorationPanel.rootView.content.pickCustomImage()

        #expect(picker.shown.map(\.folder) == [folder])
    }

    @Test("a file that is chosen in the open panel is read, and its picture is the background")
    func chosenFileIsTheBackground() async throws {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let url = try file("dusk.png", in: folder)
        let picture = PreviewEditor.ownPicture(width: 64, height: 40)
        let picker = FakeImagePicker()
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let (view, state) = make(
            picker: picker, memory: memory,
            customImageLoad: { read in read == url ? picture : nil })
        view.decorationPanel.rootView.content.pickCustomImage()

        picker.pick(url)
        for _ in 0..<10 { await Task.yield() }

        #expect(state.customImage === picture)
        #expect(state.decorationStyle.background == .customImage)
        #expect(!picker.isShowing)
        // The folder is the one that the next panel starts in.
        #expect(memory.customImageFolder()?.standardizedFileURL == folder.url.standardizedFileURL)
        view.decorationPanel.rootView.content.pickCustomImage()
        #expect(
            picker.shown.last?.folder?.standardizedFileURL == folder.url.standardizedFileURL)
    }

    @Test("a panel that is cancelled changes nothing, and lets the panel of the decoration go")
    func cancelledPanel() async {
        let picker = FakeImagePicker()
        let (view, state) = make(picker: picker)
        view.decorationPanel.rootView.content.pickCustomImage()
        #expect(view.isPanelHeld)

        picker.cancel()
        for _ in 0..<10 { await Task.yield() }

        #expect(!view.isPanelHeld)
        #expect(state.customImage == nil)
        #expect(state.customImageStatus == .idle)
        #expect(state.decorationStyle == .standard)
    }

    @Test("a window that is closed lets go of the open panel, and one that is not does not")
    func closingLetsGoOfTheOpenPanel() {
        let picker = FakeImagePicker()
        let (view, _, window) = makeWindowed(picker: picker)
        defer { withExtendedLifetime(window) {} }
        view.decorationPanel.rootView.content.pickCustomImage()

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(picker.dismissals == 0)
        #expect(picker.isShowing)

        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
        #expect(picker.dismissals == 1)
        #expect(!picker.isShowing)
    }

    // PARKED (custom color entry): the test of the color panel that the custom swatch showed. It
    // goes with the entry that is commented out in `DecorationPanel`, `EditorState` and
    // `EditorContentView`; bring it back with it.
    //
    // @Test(
    //     "the custom swatch asks the color panel for a color, which starts from the teal when there is none"
    // )
    // func customAsksForAColor() {
    //     let picker = FakeColorPicker()
    //     let (view, _) = make(picker: picker)
    //
    //     view.decorationPanel.rootView.pickCustomColor()
    //
    //     #expect(picker.shown == [.standard])
    // }
    //
    // @Test("the color panel starts from the color that the user chose last")
    // func customStartsFromTheLastColor() {
    //     let picker = FakeColorPicker()
    //     let (view, state) = make(picker: picker)
    //     let chosen = DecorationColor(200, 30, 90)
    //     state.setDecorationBackground(.custom(chosen))
    //     state.setDecorationBackground(.solid(.white))
    //
    //     view.decorationPanel.rootView.pickCustomColor()
    //
    //     #expect(picker.shown == [chosen])
    // }
    //
    // @Test("every color that is picked is the background as it is picked, and is remembered")
    // func pickedColorsAreTheBackground() {
    //     let picker = FakeColorPicker()
    //     let (view, state) = make(picker: picker)
    //     view.decorationPanel.rootView.pickCustomColor()
    //
    //     let first = DecorationColor(10, 20, 30)
    //     let second = DecorationColor(250, 240, 230)
    //     picker.pick(first)
    //     #expect(state.decorationStyle.background == .custom(first))
    //     #expect(state.decorationStyle.customColor == first)
    //     picker.pick(second)
    //     #expect(state.decorationStyle.background == .custom(second))
    //     #expect(state.decorationStyle.customColor == second)
    // }
    //
    // @Test("a window that is closed lets go of the color panel, and one that is not does not")
    // func closingLetsGoOfTheColorPanel() {
    //     let picker = FakeColorPicker()
    //     let (view, _, window) = makeWindowed(picker: picker)
    //     defer { withExtendedLifetime(window) {} }
    //     view.decorationPanel.rootView.pickCustomColor()
    //
    //     NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
    //     #expect(picker.dismissals == 0)
    //     #expect(picker.isShowing)
    //
    //     NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
    //     #expect(picker.dismissals == 1)
    //     #expect(!picker.isShowing)
    // }

    // MARK: The scroller

    @Test(
        "a legacy scroller at the edge, which has a place of its own, moves the handle in by its width"
    )
    func scrollerMovesTheHandle() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        view.scrollView.scrollerStyle = .legacy
        #expect(view.scrollerInset == 0)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))

        // A zoom that makes the canvas larger than the window has a scroller.
        state.userZoomed(to: 2)
        let appeared = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.scrollerInset > 0
        })
        #expect(appeared)
        view.layoutSubtreeIfNeeded()

        // The inset is the width the scroller really has on this system, whatever that is.
        let width = view.scrollerInset
        #expect(width > 0)
        #expect(width == view.scrollView.verticalScroller?.frame.width)
        #expect(view.edgeHandle.frame == CGRect(x: 822 - width, y: 0, width: 26, height: 548))
        // The strip is the width of the scroller away from the edge, and not over it.
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .away)
        #expect(view.zone(at: CGPoint(x: 848 - width - 1, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 848 - width - 12.5, y: 274)) == .away)

        // The pointer in that strip brings the handle up there, and the lens that is up is the one
        // left of the scroller: it is the handle's, and the scroller, which is its own, is not.
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 848 - width - 5, y: 274)))
        scheduler.advance(by: EdgeReveal.showDelay)
        #expect(view.edgeHandle.isShown)
        #expect(view.zone(at: CGPoint(x: 848 - width - 10, y: 274)) == .handle)
        #expect(view.zone(at: CGPoint(x: 848 - width - 25, y: 274)) == .handle)
        #expect(view.zone(at: CGPoint(x: 848 - width + 3, y: 274)) == .away)
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .away)

        // The panel that is out has the edge and the scroller under it; the handle is down, and
        // is still at the scroller's side when the panel goes back.
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(view.edgeHandle.frame == CGRect(x: 822 - width, y: 0, width: 26, height: 548))
        #expect(!view.edgeHandle.isShown)
        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(view.edgeHandle.frame == CGRect(x: 822 - width, y: 0, width: 26, height: 548))
        // PARKED (handle beside the open panel): with the panel out the handle was at its side,
        // x: 558, and not at the scroller's.

        // Back to what fits, the scroller is gone, and the handle is at the edge again.
        state.userZoomed(to: 0.5)
        let gone = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.scrollerInset == 0
        })
        #expect(gone)
        view.layoutSubtreeIfNeeded()
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))

        // A scroller that comes while the panel is out is under the panel, and the handle steps
        // aside for it at once, so that it is where it should be when the panel goes back.
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        state.userZoomed(to: 2)
        let cameAgain = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.scrollerInset > 0
        })
        #expect(cameAgain)
        view.layoutSubtreeIfNeeded()
        #expect(
            view.edgeHandle.frame
                == CGRect(x: 822 - view.scrollerInset, y: 0, width: 26, height: 548))
        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(
            view.edgeHandle.frame
                == CGRect(x: 822 - view.scrollerInset, y: 0, width: 26, height: 548))
    }

    @Test(
        "an overlay scroller floats over the canvas and takes no room: the handle is at the edge of the window, and the strip reaches the edge"
    )
    func overlayScrollerTakesNoRoom() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        view.scrollView.scrollerStyle = .overlay

        // A zoom that makes the canvas larger than the window: there is a scroller, and it is not
        // hidden. It has no place of its own, and the canvas is as wide as it was.
        state.userZoomed(to: 2)
        let scroller = try #require(view.scrollView.verticalScroller)
        let appeared = spin(until: {
            view.layoutSubtreeIfNeeded()
            return !scroller.isHidden
        })
        #expect(appeared)
        view.layoutSubtreeIfNeeded()
        #expect(view.scrollView.contentSize.width == 848)

        #expect(view.scrollerInset == 0)
        #expect(view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548))
        // The strip reaches the edge of the window, as it does with no scroller at all.
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 848, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 836.5, y: 274)) == .edge)
        #expect(view.zone(at: CGPoint(x: 835.5, y: 274)) == .away)

        // The pointer at the very edge brings the handle up, and the lens is the one that is
        // drawn at the edge, on the pointer.
        try view.mouseMoved(with: moved(view, to: CGPoint(x: 847, y: 274)))
        scheduler.advance(by: EdgeReveal.showDelay)
        #expect(view.edgeHandle.isShown)
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .handle)
        #expect(view.zone(at: CGPoint(x: 822.5, y: 274)) == .handle)
        #expect(view.hitTest(CGPoint(x: 847, y: 274)) === view.edgeHandle)
    }

    @Test(
        "a scroller that turns from a legacy one into an overlay one gives its room to the handle")
    func scrollerStyleChanges() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler)
        defer { withExtendedLifetime(window) {} }
        view.scrollView.scrollerStyle = .legacy
        state.userZoomed(to: 2)
        let legacy = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.scrollerInset > 0
        })
        #expect(legacy)
        view.layoutSubtreeIfNeeded()
        let width = view.scrollerInset
        #expect(view.edgeHandle.frame == CGRect(x: 822 - width, y: 0, width: 26, height: 548))

        // The pointer is brought to the edge when the scroller turns (a mouse is unplugged, a
        // setting is changed): the handle is at the edge, and the strip reaches it.
        view.scrollView.scrollerStyle = .overlay
        let overlay = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.edgeHandle.frame == CGRect(x: 822, y: 0, width: 26, height: 548)
        })
        #expect(overlay)
        #expect(view.scrollerInset == 0)
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .edge)

        // And back.
        view.scrollView.scrollerStyle = .legacy
        let back = spin(until: {
            view.layoutSubtreeIfNeeded()
            return view.edgeHandle.frame
                == CGRect(x: 822 - width, y: 0, width: 26, height: 548)
        })
        #expect(back)
        #expect(view.zone(at: CGPoint(x: 847, y: 274)) == .away)
    }

    // MARK: The slide

    @Test(
        "with motion, the panel slides out of the edge and back, and is hidden when it is back; the handle stays at the edge"
    )
    func slides() throws {
        let scheduler = ManualScheduler()
        let (view, state, window) = makeWindowed(scheduler: scheduler, reduceMotion: false)
        defer { withExtendedLifetime(window) {} }

        // A hidden window may never receive a display tick. Record the real animation requests
        // and advance the constraint and the clock separately, including the time in between.
        let animate = view.animatePanelOffset
        func apply(_ constraint: NSLayoutConstraint, _ value: CGFloat) {
            // Keep the real animator proxy. Even a zero-duration animation can wait for a
            // display tick, so make just this property apply its target synchronously.
            constraint.animations = [NSAnimatablePropertyKey("constant"): NSNull()]
            animate(constraint, value)
            view.layoutSubtreeIfNeeded()
        }
        var moves: [(constraint: NSLayoutConstraint, target: CGFloat, duration: TimeInterval)] = []
        view.animatePanelOffset = { constraint, target in
            moves.append((constraint, target, NSAnimationContext.current.duration))
        }

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        let outward = try #require(moves.first)
        #expect(moves.count == 1)
        #expect(outward.target == 0)
        #expect(outward.duration == 0.22)
        apply(outward.constraint, outward.target)
        #expect(view.decorationPanel.frame.minX == 584)
        #expect(view.edgeHandle.frame.maxX == 848)
        #expect(view.scrollView.frame.width == 848)

        state.setDecorationPanel(open: false)
        try #require(moves.count == 2)
        let inward = moves[1]
        #expect(inward.constraint === outward.constraint)
        #expect(inward.target == 264)
        #expect(inward.duration == 0.18)
        scheduler.advance(by: inward.duration / 2)
        apply(inward.constraint, inward.target / 2)
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 716)
        #expect(view.edgeHandle.frame.maxX == 848)

        apply(inward.constraint, inward.target)
        scheduler.advance(by: inward.duration / 2)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        #expect(view.edgeHandle.frame.maxX == 848)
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
        #expect(!view.edgeHandle.isShown)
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

    @Test(
        "with less motion asked for, the panel is where it goes at once, in a window as well, and the handle is not moved"
    )
    func lessMotion() {
        let (view, state, window) = makeWindowed(reduceMotion: true)
        defer { withExtendedLifetime(window) {} }

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 584)
        #expect(view.edgeHandle.frame.minX == 822)
        // PARKED (handle beside the open panel): it was at the panel's side, 558.
        // #expect(view.edgeHandle.frame.minX == 558)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame.minX == 848)
        #expect(view.edgeHandle.frame.minX == 822)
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
