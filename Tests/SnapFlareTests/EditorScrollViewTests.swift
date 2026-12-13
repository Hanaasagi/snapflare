import AppKit
import Combine
import Testing

@testable import SnapFlare

/// The scroll view around the canvas, in no window: how it centers a canvas that is smaller than
/// it, and how it and the zoom of the editor state follow each other. The feel of a trackpad
/// pinch and of scrolling is for the L4 steps of F-005.
@MainActor
@Suite("EditorScrollView")
struct EditorScrollViewTests {
    private struct Harness {
        let state: EditorState
        let canvas: EditorCanvasView
        let scroll: EditorScrollView
    }

    private func harness(
        image: CGSize = CGSize(width: 800, height: 500),
        viewport: CGSize = CGSize(width: 1000, height: 700),
        scrollerWidth: CGFloat = 0
    ) -> Harness {
        let state = EditorState(imageSize: image, viewport: viewport, scrollerWidth: scrollerWidth)
        let shot = Shot(
            image: TestImages.redBlue(width: Int(image.width), height: Int(image.height)),
            scale: 1)
        let canvas = EditorCanvasView(shot: shot, state: state)
        let scroll = EditorScrollView(canvas: canvas, state: state)
        scroll.frame = CGRect(origin: .zero, size: viewport)
        scroll.layoutSubtreeIfNeeded()
        return Harness(state: state, canvas: canvas, scroll: scroll)
    }

    /// Scrolls as the system does: to a point the clip view agrees to. `scroll(to:)` itself takes
    /// any point.
    private func scroll(_ h: Harness, to point: CGPoint) {
        let clip = h.scroll.contentView
        clip.scroll(
            to: clip.constrainBoundsRect(NSRect(origin: point, size: clip.bounds.size)).origin)
        h.scroll.reflectScrolledClipView(clip)
    }

    private func resize(_ h: Harness, to size: CGSize) {
        h.scroll.setFrameSize(size)
        h.scroll.layoutSubtreeIfNeeded()
    }

    private func closeEnough(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.001) -> Bool
    {
        abs(a - b) <= tolerance
    }

    // MARK: Setup

    @Test("it zooms by magnifying, from 5% to 1600%, and shows its scrollers only when needed")
    func setup() {
        let h = harness()
        #expect(h.scroll.allowsMagnification)
        #expect(h.scroll.minMagnification == 0.05)
        #expect(h.scroll.maxMagnification == 16)
        #expect(h.scroll.autohidesScrollers)
        // The color of the page is the scroll view's to paint, behind the canvas and the window.
        #expect(h.scroll.drawsBackground)
        #expect(h.scroll.backgroundColor == .underPageBackgroundColor)
        #expect(h.scroll.documentView === h.canvas)
        #expect(h.scroll.contentView is EditorClipView)
    }

    @Test("a canvas that is smaller than the window sits in the middle of it")
    func centered() {
        let h = harness()
        // 848 × 548 in 1000 × 700: 76 points to spare on each side.
        let visible = h.scroll.documentVisibleRect
        #expect(closeEnough(visible.minX, -76))
        #expect(closeEnough(visible.minY, -76))
        #expect(h.scroll.magnification == 1)
        #expect(
            h.state.zoom
                == .fit(
                    imageSize: CGSize(width: 800, height: 500),
                    viewport: CGSize(width: 1000, height: 700)))
    }

    @Test("a canvas that is larger than the window is held to its own edges")
    func notPastTheEdges() {
        let h = harness(
            image: CGSize(width: 3000, height: 2000), viewport: CGSize(width: 600, height: 400))
        h.state.actualSize()
        scroll(h, to: CGPoint(x: -500, y: -500))
        // Zero, as far as the magnification leaves it: it can leave a speck of 1e-13.
        #expect(closeEnough(h.scroll.documentVisibleRect.minX, 0))
        #expect(closeEnough(h.scroll.documentVisibleRect.minY, 0))
        scroll(h, to: CGPoint(x: 99_999, y: 99_999))
        #expect(closeEnough(h.scroll.documentVisibleRect.maxX, 3048))
        #expect(closeEnough(h.scroll.documentVisibleRect.maxY, 2048))
    }

    @Test("a long picture opens at the fit of its width, with the top of it in view")
    func longPictureOpensAtTheTop() {
        // A scroll capture of 1660 × 4926 pixels, in a canvas of 878 × 778.
        let h = harness(
            image: CGSize(width: 830, height: 2463), viewport: CGSize(width: 878, height: 778))

        #expect(h.state.zoom == .fixed(1))
        #expect(closeEnough(h.scroll.magnification, 1, within: 0.00001))
        let visible = h.scroll.documentVisibleRect
        #expect(closeEnough(visible.minX, 0))
        #expect(closeEnough(visible.minY, 0))
        // All of the width is in view, and the rest is what the scroller is for.
        #expect(closeEnough(visible.width, 878))
        #expect(visible.height < h.canvas.frame.height)
    }

    @Test("a long picture that is as wide as the window, opens with all of its width in view")
    func longPictureOpensToTheWidth() {
        let h = harness(
            image: CGSize(width: 1660, height: 4926), viewport: CGSize(width: 1000, height: 700))

        // 1000 ÷ 1708 = 0.5854: the picture and its border are as wide as the window is.
        #expect(h.state.zoom == .fixed(0.5854))
        #expect(closeEnough(h.scroll.magnification, 0.5854, within: 0.00001))
        let visible = h.scroll.documentVisibleRect
        #expect(closeEnough(visible.minY, 0))
        #expect(visible.minX <= 0.001)
        #expect(visible.maxX >= h.canvas.frame.width - 0.001)
    }

    @Test("with a scroller that has a column of its own, the width of the picture leaves room")
    func longPictureWithAScroller() {
        let h = harness(
            image: CGSize(width: 830, height: 2463), viewport: CGSize(width: 878, height: 778),
            scrollerWidth: 15)

        #expect(h.state.zoom == .fixed(0.9829))
        #expect(closeEnough(h.scroll.magnification, 0.9829, within: 0.00001))
        #expect(closeEnough(h.scroll.documentVisibleRect.minY, 0))
    }

    // MARK: The window

    @Test("a fit follows the window as it gets smaller")
    func fitFollowsTheWindow() {
        let h = harness()
        resize(h, to: CGSize(width: 600, height: 400))

        // 600 ÷ 848 = 0.7075, and 400 ÷ 548 is more.
        #expect(h.state.zoom.mode == .fit)
        #expect(closeEnough(h.state.zoom.scale, 0.7075, within: 0.00001))
        #expect(closeEnough(h.scroll.magnification, h.state.zoom.scale, within: 0.00001))
    }

    @Test("a fit follows the window as it gets bigger, but not past 100%")
    func fitStopsAtOneHundred() {
        let h = harness(viewport: CGSize(width: 600, height: 400))
        #expect(h.scroll.magnification < 1)
        resize(h, to: CGSize(width: 1400, height: 1000))
        #expect(h.scroll.magnification == 1)
    }

    @Test("a scale that was chosen stays when the window changes")
    func fixedStays() {
        let h = harness()
        h.state.zoomIn()
        #expect(h.state.zoom.mode == .fixed)
        #expect(closeEnough(h.scroll.magnification, 1.25))

        resize(h, to: CGSize(width: 600, height: 400))
        #expect(closeEnough(h.scroll.magnification, 1.25))
        #expect(closeEnough(h.state.zoom.scale, 1.25))
    }

    // MARK: The zoom

    @Test("the buttons and the keys zoom the scroll view to the scale of the state")
    func stateDrivesTheScrollView() {
        let h = harness()
        h.state.actualSize()
        #expect(h.scroll.magnification == 1)
        h.state.zoomOut()
        #expect(closeEnough(h.scroll.magnification, 0.8))
        h.state.fitToWindow()
        #expect(h.state.zoom.mode == .fit)
        #expect(h.scroll.magnification == 1)
        h.state.userZoomed(to: 4)
        #expect(h.scroll.magnification == 4)
    }

    @Test("a zoom the state asked for is not told back to it as a pinch")
    func stateZoomIsNotAPinch() {
        let h = harness()
        h.state.actualSize()
        var zooms: [EditorZoom] = []
        let subscription = h.state.$zoom.sink { zooms.append($0) }

        h.state.zoomOut()
        h.state.fitToWindow()
        subscription.cancel()

        // What it was, and one change for each of the two. A pinch told back would add one each.
        #expect(zooms.map(\.mode) == [.fixed, .fixed, .fit])
    }

    @Test("a pinch on the trackpad is a scale the user chose")
    func pinch() {
        let h = harness()
        h.scroll.setMagnification(2, centeredAt: CGPoint(x: 424, y: 274))

        #expect(h.state.zoom.mode == .fixed)
        #expect(closeEnough(h.state.zoom.scale, 2))
        // And it stays when the window changes.
        resize(h, to: CGSize(width: 600, height: 400))
        #expect(closeEnough(h.scroll.magnification, 2))
    }

    @Test("zooming keeps the middle of what is in the window where it is")
    func zoomKeepsTheCenter() {
        let h = harness(
            image: CGSize(width: 3000, height: 2000), viewport: CGSize(width: 600, height: 400))
        h.state.actualSize()
        scroll(h, to: CGPoint(x: 1000, y: 500))
        let before = h.scroll.documentVisibleRect
        #expect(closeEnough(before.midX, 1300))
        #expect(closeEnough(before.midY, 700))

        h.state.zoomIn()

        let after = h.scroll.documentVisibleRect
        #expect(closeEnough(h.scroll.magnification, 1.25))
        #expect(closeEnough(after.midX, 1300, within: 0.5))
        #expect(closeEnough(after.midY, 700, within: 0.5))
    }
}
