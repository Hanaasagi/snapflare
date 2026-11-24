import AppKit
import Testing

@testable import SnapFlare

/// What fills the content of the editor window, in no window: where the two bars and the
/// canvas go, and that the canvas follows the size of the window. How it looks is for the
/// previews of the bars and of the canvas, and how the window itself behaves for the L4 steps.
@MainActor
@Suite("EditorContentView")
struct EditorContentViewTests {
    private func make(
        image: CGSize = CGSize(width: 800, height: 500),
        content: CGSize = CGSize(width: 848, height: 628)
    ) -> (view: EditorContentView, state: EditorState) {
        let state = EditorState(
            imageSize: image,
            viewport: CGSize(width: content.width, height: content.height - 80))
        let shot = Shot(
            image: TestImages.redBlue(width: Int(image.width), height: Int(image.height)),
            scale: 1)
        let view = EditorContentView(shot: shot, state: state, onSave: {}, onCopy: {})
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
        let (view, _) = make(content: CGSize(width: 560, height: 360))

        #expect(view.mainBar.frame.height == 44)
        #expect(view.attributeBar.frame.height == 36)
        #expect(view.scrollView.frame == CGRect(x: 0, y: 0, width: 560, height: 280))
    }

    @Test("the canvas is in the scroll view, and the scroll view is the one of the editor")
    func canvas() {
        let (view, _) = make()

        #expect(view.scrollView.documentView is EditorCanvasView)
        #expect(view.scrollView.contentView is EditorClipView)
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
