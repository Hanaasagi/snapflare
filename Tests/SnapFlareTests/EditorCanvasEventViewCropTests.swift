import AppKit
import Testing

@testable import SnapFlare

/// The mouse on the canvas when the picture is cut (F-005, M10.2): the canvas has the corner of
/// the picture 24 points in from its own, so a point of the canvas is a point of the screenshot
/// that is 300 and 100 more to the right and down than it is without a crop. The events are
/// synthesized on a view that is in no window.
@MainActor
@Suite("EditorCanvasEventViewCrop")
struct EditorCanvasEventViewCropTests {
    private static let padding = EditorGeometry.canvasPadding
    /// The part that is kept: 300 × 200 points from (300, 100).
    private static let cut = CGRect(x: 300, y: 100, width: 300, height: 200)

    private struct Harness {
        let state: EditorState
        let canvas: EditorCanvasView
        let layer: EditorCanvasEventView
    }

    private func harness(tool: EditorTool) -> Harness {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        let canvas = EditorCanvasView(shot: shot, state: state)
        let layer = canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first!
        state.crop(to: Self.cut)
        state.selectTool(tool)
        return Harness(state: state, canvas: canvas, layer: layer)
    }

    /// The event of a mouse that is at `point` of the screenshot, which is in the picture or in
    /// the border round it.
    private func mouse(
        _ type: NSEvent.EventType, at point: CGPoint, in harness: Harness, clickCount: Int = 1
    ) -> NSEvent {
        let origin = harness.state.tool == .crop ? CGPoint.zero : Self.cut.origin
        let onCanvas = CGPoint(
            x: point.x - origin.x + Self.padding, y: point.y - origin.y + Self.padding)
        return NSEvent.mouseEvent(
            with: type, location: harness.canvas.convert(onCanvas, to: nil), modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: clickCount,
            pressure: 1)!
    }

    private func drag(_ h: Harness, from: CGPoint, to: CGPoint) {
        h.layer.mouseDown(with: mouse(.leftMouseDown, at: from, in: h))
        h.layer.mouseDragged(with: mouse(.leftMouseDragged, at: to, in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: to, in: h))
    }

    private func close(_ a: CGPoint, _ b: CGPoint) -> Bool {
        abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001
    }

    @Test("a drag makes an annotation at the points of the screenshot, not of the picture")
    func drawing() throws {
        let h = harness(tool: .rectangle)
        drag(h, from: CGPoint(x: 350, y: 150), to: CGPoint(x: 450, y: 250))

        let annotation = try #require(h.state.annotations.first)
        #expect(close(annotation.start, CGPoint(x: 350, y: 150)))
        #expect(close(annotation.end, CGPoint(x: 450, y: 250)))
    }

    @Test("a drag that starts in the border is held to the picture, not to the screenshot")
    func border() throws {
        let h = harness(tool: .rectangle)
        // The point (290, 90) of the screenshot is in the border of the canvas.
        drag(h, from: CGPoint(x: 290, y: 90), to: CGPoint(x: 400, y: 200))

        let annotation = try #require(h.state.annotations.first)
        #expect(close(annotation.start, CGPoint(x: 300, y: 100)))
    }

    @Test("a click with the select tool takes hold of what is under it on the picture")
    func selecting() {
        let h = harness(tool: .rectangle)
        h.state.setFilled(true)
        drag(h, from: CGPoint(x: 350, y: 150), to: CGPoint(x: 450, y: 250))
        h.state.selectTool(.select)
        #expect(h.state.selection == nil)

        h.layer.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 400, y: 200), in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 400, y: 200), in: h))

        #expect(h.state.selection != nil)
    }

    @Test(
        "a drag outside the old choice starts another one, at the points of the screenshot")
    func choosing() {
        let h = harness(tool: .crop)
        drag(h, from: CGPoint(x: 250, y: 150), to: CGPoint(x: 450, y: 250))

        #expect(h.state.cropSelection == CGRect(x: 250, y: 150, width: 200, height: 100))
        #expect(h.state.crop == Self.cut)
    }

    @Test("the cursor is chosen for the point of the screenshot that is under the mouse")
    func cursor() {
        let h = harness(tool: .crop)
        let nowhere = mouse(.mouseMoved, at: CGPoint(x: 200, y: 200), in: h)
        #expect(h.layer.cursor(for: nowhere) == .crosshair)

        drag(h, from: CGPoint(x: 250, y: 150), to: CGPoint(x: 450, y: 250))

        // In the choice, away from its handles: a hand. On a handle: the way it pulls.
        let inside = mouse(.mouseMoved, at: CGPoint(x: 400, y: 200), in: h)
        #expect(h.layer.cursor(for: inside) == .openHand)
        let onAnEdge = mouse(.mouseMoved, at: CGPoint(x: 450, y: 200), in: h)
        #expect(h.layer.cursor(for: onAnEdge) == .resizeHorizontal)
        let outside = mouse(.mouseMoved, at: CGPoint(x: 550, y: 280), in: h)
        #expect(h.layer.cursor(for: outside) == .crosshair)
    }
}
