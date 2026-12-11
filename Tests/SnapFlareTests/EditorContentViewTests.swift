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
    private func make(
        image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 628),
        auto: (EditorState) -> AutoMosaic = { AutoMosaic(state: $0, detect: { [] }) },
        picture: ((Int, Int) -> CGImage)? = nil
    ) -> (view: EditorContentView, state: EditorState) {
        let state = EditorState(
            imageSize: image,
            viewport: CGSize(width: content.width, height: content.height - 80))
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
}
