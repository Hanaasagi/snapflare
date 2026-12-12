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
    ///   - panelOpen: Whether the panel of the decoration is open when the window is made.
    private func make(
        image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 628),
        auto: (EditorState) -> AutoMosaic = { AutoMosaic(state: $0, detect: { [] }) },
        picture: ((Int, Int) -> CGImage)? = nil, panelOpen: Bool = false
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
            shot: shot, state: state, auto: auto(state), onSave: {}, onCopy: {})
        view.frame = CGRect(origin: .zero, size: content)
        view.layoutSubtreeIfNeeded()
        return (view, state)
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
        // The main bar asks for 752 points in this process with its ten tools and the decoration,
        // in English (the application needs 16 less): the narrowest window, 768, has the room
        // for it.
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
        #expect(view.subviews.last === view.overlay)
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

    // MARK: The panel of the decoration

    @Test("the panel is not there until it is opened, and the canvas has all the width")
    func panelClosed() {
        let (view, _) = make()

        #expect(view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("an open panel is a column on the right, under the bars, and the canvas has the rest")
    func panelOpen() {
        let (view, state) = make()
        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()

        #expect(!view.decorationPanel.isHidden)
        #expect(view.decorationPanel.frame == CGRect(x: 584, y: 0, width: 264, height: 548))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 584, height: 548))
        // The bars have the whole width: the panel starts under them.
        #expect(view.mainBar.frame == CGRect(x: 0, y: 584, width: 848, height: 44))
        #expect(view.attributeBar.frame == CGRect(x: 0, y: 548, width: 848, height: 36))
        // What is over the canvas is over the canvas, and not over the panel.
        #expect(view.overlay.frame == view.scrollView.frame)
        #expect(view.cropOverlay.frame == view.scrollView.frame)
    }

    @Test("a window that is made with the panel open has it")
    func panelOpenAtTheStart() {
        let (view, _) = make(panelOpen: true)

        #expect(!view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 584, height: 548))
    }

    @Test("closing the panel gives the room back to the canvas")
    func panelCloses() {
        let (view, state) = make(panelOpen: true)
        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("the panel keeps its width in a larger window, and the canvas takes the rest")
    func panelAndResizing() {
        let (view, _) = make(panelOpen: true)

        view.setFrameSize(CGSize(width: 1200, height: 900))
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.frame == CGRect(x: 936, y: 0, width: 264, height: 820))
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 936, height: 820))
    }

    @Test("the zoom that fits follows the panel: a narrower canvas is a smaller picture")
    func zoomFollowsThePanel() {
        let (view, state) = make()
        #expect(state.zoom.scale == 1)

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        // The canvas of the image is 848 wide and has 584 now: 584 ÷ 848, rounded down.
        #expect(state.zoom.scale == 0.6886)
        #expect(view.scrollView.magnification == 0.6886)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(state.zoom.scale == 1)
        #expect(view.scrollView.magnification == 1)
    }

    @Test("a zoom that is fixed stays when the panel comes and goes")
    func fixedZoomStaysWithThePanel() {
        let (view, state) = make()
        state.userZoomed(to: 0.5)
        view.layoutSubtreeIfNeeded()

        state.setDecorationPanel(open: true)
        view.layoutSubtreeIfNeeded()
        #expect(state.zoom == .fixed(0.5))
        #expect(view.scrollView.magnification == 0.5)

        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        #expect(state.zoom == .fixed(0.5))
        #expect(view.scrollView.magnification == 0.5)
    }

    @Test("the crop tool closes the panel, and the canvas has the width again")
    func cropClosesThePanel() {
        let (view, state) = make(panelOpen: true)

        state.selectTool(.crop)
        view.layoutSubtreeIfNeeded()

        #expect(view.decorationPanel.isHidden)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 848, height: 548))
    }

    @Test("a click in the column of the panel is the panel's, and not the canvas's")
    func panelTakesTheMouse() throws {
        let (view, state) = make(panelOpen: true)
        let inPanel = CGPoint(x: view.decorationPanel.frame.midX, y: 20)
        let inCanvas = CGPoint(x: 100, y: 20)

        let panelHit = try #require(view.hitTest(inPanel))
        #expect(panelHit.isDescendant(of: view.decorationPanel))
        let canvasHit = try #require(view.hitTest(inCanvas))
        #expect(canvasHit.isDescendant(of: view.scrollView))

        // Closed, the column has no view at all: the canvas has the point.
        state.setDecorationPanel(open: false)
        view.layoutSubtreeIfNeeded()
        let after = try #require(view.hitTest(inPanel))
        #expect(!after.isDescendant(of: view.decorationPanel))
    }
}
