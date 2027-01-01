import AppKit
import Testing

@testable import SnapFlare

/// What the scroll view shows of the canvas when the picture is cut or the cut is taken back
/// (F-005, M10.2), in no window: at a fixed zoom the picture stays where it is on the screen, a
/// canvas that gets smaller than the window sits in its middle, and a fit goes on fitting. How
/// it feels with a trackpad is for the L4 steps of F-005.
@MainActor
@Suite("EditorCanvasCropScroll")
struct EditorCanvasCropScrollTests {
    private struct Harness {
        let state: EditorState
        let canvas: EditorCanvasView
        let scroll: EditorScrollView
    }

    private func harness(
        image: CGSize = CGSize(width: 800, height: 500), viewport: CGSize
    ) -> Harness {
        let state = EditorState(imageSize: image, viewport: viewport)
        let shot = Shot(
            image: TestImages.redBlue(width: Int(image.width), height: Int(image.height)),
            scale: 1)
        let canvas = EditorCanvasView(shot: shot, state: state)
        let scroll = EditorScrollView(canvas: canvas, state: state)
        scroll.frame = CGRect(origin: .zero, size: viewport)
        scroll.layoutSubtreeIfNeeded()
        return Harness(state: state, canvas: canvas, scroll: scroll)
    }

    /// Scrolls as the system does: to a point the clip view agrees to.
    private func scroll(_ h: Harness, to point: CGPoint) {
        let clip = h.scroll.contentView
        clip.scroll(
            to: clip.constrainBoundsRect(NSRect(origin: point, size: clip.bounds.size)).origin)
        h.scroll.reflectScrolledClipView(clip)
    }

    private func closeEnough(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.001) -> Bool
    {
        abs(a - b) <= tolerance
    }

    /// Where a point of the screenshot is in the window, from the top left of the scroll view,
    /// at a zoom of 100%.
    private func place(of point: CGPoint, in h: Harness) -> CGPoint {
        let canvas = EditorCanvasGeometry.canvasPoint(
            forImagePoint: point, picture: h.state.picture)
        let visible = h.scroll.documentVisibleRect
        return CGPoint(x: canvas.x - visible.minX, y: canvas.y - visible.minY)
    }

    private let cut = CGRect(x: 200, y: 100, width: 500, height: 350)

    @Test("at a fixed zoom a crop keeps the picture where it was on the screen")
    func staysInPlace() {
        let h = harness(viewport: CGSize(width: 300, height: 200))
        h.state.actualSize()
        scroll(h, to: CGPoint(x: 350, y: 250))
        let before = place(of: CGPoint(x: 400, y: 300), in: h)
        #expect(closeEnough(before.x, 74) && closeEnough(before.y, 74))

        h.state.crop(to: cut)

        let after = place(of: CGPoint(x: 400, y: 300), in: h)
        #expect(closeEnough(after.x, 74) && closeEnough(after.y, 74))
        #expect(h.scroll.magnification == 1)
        #expect(h.scroll.documentVisibleRect.size == CGSize(width: 300, height: 200))
    }

    @Test("an undo of the crop keeps the picture where it is on the screen too")
    func undoStaysInPlace() {
        let h = harness(viewport: CGSize(width: 300, height: 200))
        h.state.actualSize()
        scroll(h, to: CGPoint(x: 350, y: 250))
        h.state.crop(to: cut)
        let cropped = place(of: CGPoint(x: 400, y: 300), in: h)

        h.state.undo()

        let undone = place(of: CGPoint(x: 400, y: 300), in: h)
        #expect(closeEnough(undone.x, cropped.x) && closeEnough(undone.y, cropped.y))
        #expect(closeEnough(h.scroll.documentVisibleRect.minX, 350))
        #expect(closeEnough(h.scroll.documentVisibleRect.minY, 250))
    }

    @Test("a canvas that is held to its edges stays held to them")
    func heldToTheEdges() {
        let h = harness(viewport: CGSize(width: 300, height: 200))
        h.state.actualSize()
        scroll(h, to: .zero)

        h.state.crop(to: cut)

        // The picture would have to be moved up and left of the canvas to stay in place.
        #expect(h.scroll.documentVisibleRect.origin == .zero)
    }

    @Test("a canvas that gets smaller than the window sits in the middle of it")
    func centered() {
        let h = harness(viewport: CGSize(width: 1000, height: 700))
        h.state.actualSize()

        h.state.crop(to: CGRect(x: 200, y: 100, width: 300, height: 200))

        // The canvas is 348 × 248.
        let visible = h.scroll.documentVisibleRect
        #expect(closeEnough(visible.minX, (348 - 1000) / 2))
        #expect(closeEnough(visible.minY, (248 - 700) / 2))
    }

    @Test("a fit goes on fitting: the picture is as large as the window allows, in the middle")
    func fitFollowsThePicture() {
        let h = harness(
            image: CGSize(width: 2000, height: 1000), viewport: CGSize(width: 600, height: 400))
        #expect(h.state.zoom.mode == .fit)
        #expect(h.state.zoom.scale < 0.5)

        h.state.crop(to: CGRect(x: 0, y: 0, width: 400, height: 200))

        // The canvas is 448 × 248, which the window has room for at 100%.
        #expect(h.state.zoom.mode == .fit)
        #expect(closeEnough(h.state.zoom.scale, 1, within: 0.00001))
        #expect(closeEnough(h.scroll.magnification, 1, within: 0.00001))
        let visible = h.scroll.documentVisibleRect
        #expect(closeEnough(visible.minX, (448 - 600) / 2))
        #expect(closeEnough(visible.minY, (248 - 400) / 2))

        h.state.undo()

        #expect(h.state.zoom.mode == .fit)
        #expect(h.state.zoom.scale < 0.5)
    }

    @Test("cancel restores the scroll position and scale from before reopening the crop")
    func recropRestoresViewport() {
        let h = harness(viewport: CGSize(width: 300, height: 200))
        h.state.actualSize()
        h.state.crop(to: cut)
        scroll(h, to: CGPoint(x: 100, y: 90))
        let before = h.scroll.documentVisibleRect
        h.state.selectTool(.crop)
        #expect(closeEnough(h.scroll.documentVisibleRect.minX, before.minX + cut.minX))
        h.state.zoomIn()
        scroll(h, to: .zero)
        h.state.cancelCrop()
        #expect(h.state.zoom == .actualSize)
        #expect(h.scroll.documentVisibleRect == before)
    }

    @Test("undo and redo reveal distant choices on a long screenshot")
    func recropHistoryScroll() {
        let h = harness(
            image: CGSize(width: 600, height: 4000),
            viewport: CGSize(width: 800, height: 600))
        h.state.crop(to: CGRect(x: 100, y: 100, width: 400, height: 300))
        h.state.crop(to: CGRect(x: 100, y: 3500, width: 400, height: 300))
        h.state.selectTool(.crop)
        h.state.undo()
        #expect(h.scroll.documentVisibleRect.contains(CGPoint(x: 324, y: 274)))
        h.state.redo()
        #expect(h.scroll.documentVisibleRect.contains(CGPoint(x: 324, y: 3674)))
    }

    @Test("a fitted crop near the bottom of a long image stays in reach when reopened")
    func recropLongImage() {
        let h = harness(
            image: CGSize(width: 600, height: 4000),
            viewport: CGSize(width: 800, height: 600))
        let bottom = CGRect(x: 100, y: 3500, width: 400, height: 300)
        h.state.crop(to: bottom)
        h.state.fitToWindow()
        h.state.selectTool(.crop)
        #expect(h.scroll.magnification == 1)
        #expect(h.scroll.documentVisibleRect.contains(CGPoint(x: 324, y: 3674)))
        h.state.cancelCrop()
        #expect(h.state.zoom.mode == .fit)
        #expect(h.state.frame == bottom)
    }
}
