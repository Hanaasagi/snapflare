import AppKit
import Testing

@testable import SnapFlare

/// The two buttons under what the crop tool has chosen (F-005, M10.2), and the view that holds
/// them over the picture: where they go, that they follow the selection, the scrolling and the
/// zoom, that a click on them is the ✓ or the ✕, and that the mouse goes through the view
/// everywhere else. In no window; how they sit on a real picture is for the Previews (L3) and the
/// real screen (L4).
@MainActor
@Suite("EditorCropOverlayView")
struct EditorCropOverlayViewTests {
    private struct Rig {
        let state: EditorState
        let canvas: EditorCanvasView
        let scroll: EditorScrollView
        let overlay: EditorCropOverlayView
        let container: NSView
    }

    /// The canvas in its scroll view, with the overlay over it, as the content of the editor
    /// has them; the zoom is 100% and the picture is at the top left of what is seen.
    private func rig(
        image: CGSize = CGSize(width: 800, height: 500),
        viewport: CGSize = CGSize(width: 900, height: 520)
    ) -> Rig {
        let state = EditorState(imageSize: image, viewport: viewport)
        let shot = Shot(
            image: TestImages.redBlue(width: Int(image.width), height: Int(image.height)),
            scale: 1)
        let canvas = EditorCanvasView(shot: shot, state: state)
        let scroll = EditorScrollView(canvas: canvas, state: state)
        let overlay = EditorCropOverlayView(state: state, locale: Locale(identifier: "en"))
        let container = NSView(frame: CGRect(origin: .zero, size: viewport))
        for view in [scroll, overlay] {
            view.frame = container.bounds
            container.addSubview(view)
        }
        overlay.follow(scroll)
        state.actualSize()
        container.layoutSubtreeIfNeeded()
        let rig = Rig(
            state: state, canvas: canvas, scroll: scroll, overlay: overlay, container: container)
        scrollTo(rig, CGPoint(x: scroll.contentView.bounds.minX, y: 0))
        return rig
    }

    /// Scrolls as the system does: to a point the clip view agrees to.
    private func scrollTo(_ r: Rig, _ point: CGPoint) {
        let clip = r.scroll.contentView
        clip.scroll(
            to: clip.constrainBoundsRect(NSRect(origin: point, size: clip.bounds.size)).origin)
        r.scroll.reflectScrolledClipView(clip)
    }

    private func choose(_ r: Rig, _ rect: CGRect) {
        r.state.selectTool(.crop)
        r.state.pointerDown(at: rect.origin)
        r.state.pointerDragged(to: CGPoint(x: rect.maxX, y: rect.maxY), constrained: false)
        r.state.pointerUp(at: CGPoint(x: rect.maxX, y: rect.maxY), constrained: false)
    }

    /// Where the selection is in the overlay, which is where it is on the screen.
    private func selection(in r: Rig) throws -> CGRect {
        let chosen = try #require(r.state.cropSelection)
        let onCanvas = EditorCanvasGeometry.canvasRect(
            forImageRect: chosen, picture: r.state.picture)
        return r.overlay.convert(onCanvas, from: r.canvas)
    }

    /// What the overlay lets the mouse reach at `point`, which is a point of the overlay: the
    /// overlay is flipped and its container is not, and a view is asked in the points of its
    /// superview.
    private func hit(_ r: Rig, _ point: CGPoint) -> NSView? {
        r.overlay.hitTest(r.overlay.convert(point, to: r.container))
    }

    /// A point of the overlay as a point of the window.
    private func windowPoint(_ r: Rig, _ point: CGPoint) -> CGPoint {
        r.overlay.convert(point, to: nil)
    }

    private func close(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.5) -> Bool {
        abs(a - b) <= tolerance
    }

    // MARK: What it is

    @Test("the two buttons are 6 points apart, ✕ then ✓, in a bar 62 by 28")
    func theBar() {
        let r = rig()
        #expect(EditorCropOverlayView.barSize == CGSize(width: 62, height: 28))
        #expect(r.overlay.bar.frame.size == CGSize(width: 62, height: 28))
        #expect(r.overlay.cancelButton.role == .cancel)
        #expect(r.overlay.applyButton.role == .apply)
        #expect(r.overlay.cancelButton.frame == CGRect(x: 0, y: 0, width: 28, height: 28))
        #expect(r.overlay.applyButton.frame == CGRect(x: 34, y: 0, width: 28, height: 28))
        #expect(r.overlay.cancelButton.superview === r.overlay.bar)
        #expect(r.overlay.applyButton.superview === r.overlay.bar)
    }

    @Test("with nothing chosen there is nothing to see: not with the tool, not before a drag")
    func hiddenWithNoSelection() {
        let r = rig()
        #expect(r.overlay.bar.isHidden)
        r.state.selectTool(.crop)
        #expect(r.overlay.bar.isHidden)
    }

    @Test("a drag shows the bar, and the tool going or the choice being ended takes it away")
    func comesAndGoes() {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(!r.overlay.bar.isHidden)

        r.state.selectTool(.arrow)
        #expect(r.overlay.bar.isHidden)

        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(!r.overlay.bar.isHidden)
        r.state.cancelCrop()
        #expect(r.overlay.bar.isHidden)

        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(!r.overlay.bar.isHidden)
        r.state.applyCrop()
        #expect(r.overlay.bar.isHidden)
    }

    // MARK: Where it goes

    @Test("it is in the middle under the selection, 12 points below it")
    func under() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        let chosen = try selection(in: r)
        let bar = r.overlay.bar.frame
        #expect(close(bar.midX, chosen.midX), "\(bar) \(chosen)")
        #expect(close(bar.minY, chosen.maxY + CropGeometry.buttonGap), "\(bar) \(chosen)")
    }

    @Test("with no room under the selection it is above it, 12 points away")
    func above() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 380, width: 200, height: 100))
        let chosen = try selection(in: r)
        let bar = r.overlay.bar.frame
        #expect(close(bar.midX, chosen.midX), "\(bar) \(chosen)")
        #expect(close(bar.maxY, chosen.minY - CropGeometry.buttonGap), "\(bar) \(chosen)")
    }

    @Test(
        "with no room above or below it is inside the selection, kept 8 points above what is seen")
    func inside() throws {
        // A picture that is taller than the window, chosen whole: it begins at the top of what is
        // seen and goes on below the bottom of it.
        let r = rig(image: CGSize(width: 800, height: 900))
        choose(r, CGRect(x: 0, y: 0, width: 800, height: 900))
        let chosen = try selection(in: r)
        let bar = r.overlay.bar.frame
        let seen = r.overlay.convert(r.scroll.contentView.frame, from: r.scroll)
        #expect(chosen.contains(bar), "\(bar) \(chosen)")
        #expect(close(bar.maxY, seen.maxY - 8), "\(bar) \(seen)")
        #expect(close(bar.midX, chosen.midX), "\(bar) \(chosen)")
    }

    @Test("with the bottom of the selection in sight and no room outside it, 10 points above that")
    func insideNearItsBottom() throws {
        // The canvas is 548 high in a window of 520: scrolled to the end, the picture whole is
        // chosen from just above the top of what is seen to 24 points above the bottom of it.
        let r = rig()
        scrollTo(r, CGPoint(x: r.scroll.contentView.bounds.minX, y: 28))
        choose(r, CGRect(x: 0, y: 0, width: 800, height: 500))
        let chosen = try selection(in: r)
        let seen = r.overlay.convert(r.scroll.contentView.frame, from: r.scroll)
        #expect(chosen.minY < seen.minY && chosen.maxY < seen.maxY - 8 - 8)
        let bar = r.overlay.bar.frame
        #expect(chosen.contains(bar), "\(bar) \(chosen)")
        #expect(close(bar.maxY, chosen.maxY - 10), "\(bar) \(chosen)")
    }

    @Test("it is kept 8 points inside what can be seen, at the left and at the right")
    func keptInside() {
        // A window of 300 points on a canvas of 848: the selection is at the edge of what is seen.
        let r = rig(viewport: CGSize(width: 300, height: 520))
        let seen = r.overlay.convert(r.scroll.contentView.frame, from: r.scroll)

        // Image x 100 is canvas x 124: the left edge of the window.
        scrollTo(r, CGPoint(x: 124, y: 0))
        choose(r, CGRect(x: 100, y: 100, width: 10, height: 100))
        #expect(close(r.overlay.bar.frame.minX, seen.minX + 8))

        // Image x 710 is canvas x 734, at the right edge of the window.
        r.state.selectTool(.arrow)
        scrollTo(r, CGPoint(x: 434, y: 0))
        choose(r, CGRect(x: 700, y: 100, width: 10, height: 100))
        #expect(close(r.overlay.bar.frame.maxX, seen.maxX - 8))
    }

    @Test("it sits on whole points, so that it is sharp")
    func wholePoints() {
        let r = rig()
        choose(r, CGRect(x: 101, y: 100, width: 201, height: 151))
        let bar = r.overlay.bar.frame
        #expect(bar.minX == bar.minX.rounded())
        #expect(bar.minY == bar.minY.rounded())
    }

    // MARK: Following

    @Test("it goes with the selection while that is dragged, and when it is moved")
    func followsTheSelection() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        let first = r.overlay.bar.frame

        // Dragging the inside moves the selection, and the bar with it.
        r.state.pointerDown(at: CGPoint(x: 200, y: 175))
        r.state.pointerDragged(to: CGPoint(x: 260, y: 195), constrained: false)
        let moving = r.overlay.bar.frame
        #expect(close(moving.minX, first.minX + 60) && close(moving.minY, first.minY + 20))
        r.state.pointerUp(at: CGPoint(x: 260, y: 195), constrained: false)

        let chosen = try selection(in: r)
        #expect(close(r.overlay.bar.frame.midX, chosen.midX))
        #expect(close(r.overlay.bar.frame.minY, chosen.maxY + CropGeometry.buttonGap))
    }

    @Test("it goes with the picture when that is scrolled")
    func followsTheScroll() throws {
        let r = rig(image: CGSize(width: 800, height: 900))
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        let before = r.overlay.bar.frame

        scrollTo(r, CGPoint(x: r.scroll.contentView.bounds.minX, y: 40))

        let after = r.overlay.bar.frame
        #expect(close(after.minY, before.minY - 40), "\(before) \(after)")
        #expect(close(after.minX, before.minX))
        let chosen = try selection(in: r)
        #expect(close(after.minY, chosen.maxY + CropGeometry.buttonGap))
    }

    @Test("it goes with the picture when that is zoomed, and is as large as ever")
    func followsTheZoom() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))

        r.state.zoomOut()
        r.container.layoutSubtreeIfNeeded()

        let chosen = try selection(in: r)
        let bar = r.overlay.bar.frame
        #expect(r.scroll.magnification < 1)
        #expect(close(bar.midX, chosen.midX), "\(bar) \(chosen)")
        #expect(close(bar.minY, chosen.maxY + CropGeometry.buttonGap), "\(bar) \(chosen)")
        #expect(bar.size == CGSize(width: 62, height: 28))
    }

    @Test("it goes with the picture when the window is made larger")
    func followsTheWindow() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 380, width: 200, height: 100))
        // No room under it, in a window of this height.
        let small = try selection(in: r)
        #expect(r.overlay.bar.frame.maxY < small.minY)

        r.container.setFrameSize(CGSize(width: 900, height: 700))
        r.scroll.frame = r.container.bounds
        r.overlay.frame = r.container.bounds
        r.container.layoutSubtreeIfNeeded()

        // Now there is room under it.
        let chosen = try selection(in: r)
        #expect(
            close(r.overlay.bar.frame.minY, chosen.maxY + CropGeometry.buttonGap),
            "\(r.overlay.bar.frame)")
    }

    @Test("it goes with what can be seen when that is made smaller, and the overlay is as it was")
    func followsWhatCanBeSeen() throws {
        let r = rig()
        choose(r, CGRect(x: 100, y: 250, width: 200, height: 100))
        // There is room under it: what is seen goes down to 520, and the selection to 374.
        let chosen = try selection(in: r)
        #expect(
            close(r.overlay.bar.frame.minY, chosen.maxY + CropGeometry.buttonGap),
            "\(r.overlay.bar.frame)")

        // The scroll view is shorter by 120 at its bottom, and the picture stays at its top.
        r.scroll.frame = CGRect(x: 0, y: 120, width: 900, height: 400)
        r.container.layoutSubtreeIfNeeded()
        let seen = r.overlay.convert(r.scroll.contentView.frame, from: r.scroll)
        #expect(close(seen.height, 400), "\(seen)")
        let still = try selection(in: r)
        #expect(close(still.minY, chosen.minY), "\(still) \(chosen)")

        // Under it there is no room now, and it is above.
        #expect(
            close(r.overlay.bar.frame.maxY, still.minY - CropGeometry.buttonGap),
            "\(r.overlay.bar.frame) \(still)")
    }

    // MARK: Clicking

    @Test("a click on ✓ cuts the picture to the selection and gives back the tool from before")
    func apply() {
        let r = rig()
        r.state.selectTool(.rectangle)
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        r.overlay.applyButton.performClick(nil)
        #expect(r.state.crop == CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(r.state.tool == .rectangle)
        #expect(r.state.cropSelection == nil)
        #expect(r.overlay.bar.isHidden)
    }

    @Test("a click on ✕ cuts nothing and gives back the tool from before")
    func cancel() {
        let r = rig()
        r.state.selectTool(.rectangle)
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        r.overlay.cancelButton.performClick(nil)
        #expect(r.state.crop == nil)
        #expect(r.state.tool == .rectangle)
        #expect(r.state.cropSelection == nil)
        #expect(r.overlay.bar.isHidden)
    }

    @Test("while Copy or Save works neither button can be used, and both can again after")
    func busy() {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(r.overlay.cancelButton.isEnabled && r.overlay.applyButton.isEnabled)

        r.state.beginExport()
        #expect(!r.overlay.cancelButton.isEnabled && !r.overlay.applyButton.isEnabled)
        r.overlay.applyButton.performClick(nil)
        #expect(r.state.crop == nil)
        #expect(r.state.cropSelection != nil)

        r.state.endExport()
        #expect(r.overlay.cancelButton.isEnabled && r.overlay.applyButton.isEnabled)
    }

    // MARK: The mouse

    @Test("the mouse goes through the overlay, except on the buttons and between them")
    func mousePassesThrough() {
        let r = rig()
        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        let bar = r.overlay.bar.frame

        #expect(hit(r, CGPoint(x: bar.minX + 14, y: bar.midY)) === r.overlay.cancelButton)
        #expect(hit(r, CGPoint(x: bar.minX + 48, y: bar.midY)) === r.overlay.applyButton)
        #expect(hit(r, CGPoint(x: bar.minX + 31, y: bar.midY)) === r.overlay.bar)

        for away in [
            CGPoint(x: 5, y: 5), CGPoint(x: 450, y: 250), CGPoint(x: bar.minX - 3, y: bar.midY),
            CGPoint(x: bar.maxX + 3, y: bar.midY), CGPoint(x: bar.midX, y: bar.maxY + 3),
        ] {
            #expect(hit(r, away) == nil, "\(away)")
        }
    }

    @Test("with nothing chosen the mouse goes through everywhere")
    func mouseWithNoSelection() {
        let r = rig()
        for point in [CGPoint(x: 5, y: 5), CGPoint(x: 450, y: 250), CGPoint(x: 100, y: 300)] {
            #expect(hit(r, point) == nil)
        }
    }

    @Test("the pointer is the arrow over the bar, and the tool's elsewhere")
    func covers() {
        let r = rig()
        #expect(!r.overlay.covers(windowPoint: windowPoint(r, CGPoint(x: 400, y: 300))))

        choose(r, CGRect(x: 100, y: 100, width: 200, height: 150))
        let bar = r.overlay.bar.frame
        #expect(r.overlay.covers(windowPoint: windowPoint(r, CGPoint(x: bar.midX, y: bar.midY))))
        #expect(
            r.overlay.covers(
                windowPoint: windowPoint(r, CGPoint(x: bar.minX + 31, y: bar.midY))))
        #expect(
            !r.overlay.covers(
                windowPoint: windowPoint(r, CGPoint(x: bar.minX - 3, y: bar.midY))))
        #expect(!r.overlay.covers(windowPoint: windowPoint(r, CGPoint(x: 5, y: 5))))

        r.state.cancelCrop()
        #expect(!r.overlay.covers(windowPoint: windowPoint(r, CGPoint(x: bar.midX, y: bar.midY))))
    }

    // MARK: In the editor

    private func content() -> (view: EditorContentView, state: EditorState) {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 848, height: 548))
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        let view = EditorContentView(
            shot: shot, state: state, auto: AutoMosaic(state: state, detect: { [] }), onSave: {},
            onCopy: {}, imagePicker: FakeImagePicker())
        view.frame = CGRect(x: 0, y: 0, width: 848, height: 628)
        view.layoutSubtreeIfNeeded()
        return (view, state)
    }

    @Test("the content view has it over the canvas, under the veil, as large as the scroll view")
    func inTheContentView() throws {
        let (view, _) = content()

        #expect(view.cropOverlay.frame == view.scrollView.frame)
        let order = view.subviews
        let crop = try #require(order.firstIndex { $0 === view.cropOverlay })
        let scroll = try #require(order.firstIndex { $0 === view.scrollView })
        let veil = try #require(order.firstIndex { $0 === view.overlay })
        #expect(scroll < crop && crop < veil)
    }

    @Test("in the editor the pointer over the buttons is the arrow, with the crop tool as well")
    func pointerInTheContentView() throws {
        let (view, state) = content()
        state.actualSize()
        view.layoutSubtreeIfNeeded()

        state.selectTool(.crop)
        state.pointerDown(at: CGPoint(x: 100, y: 100))
        state.pointerDragged(to: CGPoint(x: 300, y: 250), constrained: false)
        state.pointerUp(at: CGPoint(x: 300, y: 250), constrained: false)

        let canvas = try #require(view.scrollView.documentView as? EditorCanvasView)
        let events = try #require(
            canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first)
        let bar = view.cropOverlay.bar.frame
        let onBar = view.cropOverlay.convert(CGPoint(x: bar.midX, y: bar.midY), to: nil)
        let over = try #require(
            NSEvent.mouseEvent(
                with: .mouseMoved, location: onBar, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        #expect(events.cursor(for: over) == .arrow)

        // Elsewhere on the picture, with the tool on, it is the tool's.
        let away = canvas.convert(CGPoint(x: 60, y: 60), to: nil)
        let elsewhere = try #require(
            NSEvent.mouseEvent(
                with: .mouseMoved, location: away, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        #expect(events.cursor(for: elsewhere) != .arrow)
    }
}
