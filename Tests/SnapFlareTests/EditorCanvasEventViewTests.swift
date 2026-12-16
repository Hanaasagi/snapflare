import AppKit
import Testing

@testable import SnapFlare

/// The mouse handling of the canvas, with synthesized events on a view that is in no window: a
/// window would make the test process a foreground app. What these tests cannot reach, the
/// cursor on the screen and the events a real mouse sends, is for the L4 steps of F-005.
@MainActor
@Suite("EditorCanvasEventView")
struct EditorCanvasEventViewTests {
    private static let padding = EditorGeometry.canvasPadding

    private struct Harness {
        let state: EditorState
        let canvas: EditorCanvasView
        let layer: EditorCanvasEventView
    }

    /// Where something that has the pointer is, for a test that moves it.
    @MainActor
    private final class Strip {
        var rect = CGRect.zero
    }

    private func harness(
        tool: EditorTool = .arrow,
        isCovered: @escaping @MainActor (CGPoint) -> Bool = { _ in false }
    ) -> Harness {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        let canvas = EditorCanvasView(shot: shot, state: state, isCovered: isCovered)
        let layer = canvas.subviews.compactMap { $0 as? EditorCanvasEventView }.first!
        return Harness(state: state, canvas: canvas, layer: layer)
    }

    /// The event of a mouse that is at `point` of the image, which the canvas has 24 points in
    /// from its own edge.
    private func mouse(
        _ type: NSEvent.EventType, at point: CGPoint, in harness: Harness, shift: Bool = false,
        clickCount: Int = 1
    ) -> NSEvent {
        let onCanvas = CGPoint(x: point.x + Self.padding, y: point.y + Self.padding)
        return NSEvent.mouseEvent(
            with: type, location: harness.canvas.convert(onCanvas, to: nil),
            modifierFlags: shift ? [.shift] : [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: clickCount, pressure: 1)!
    }

    private func click(_ h: Harness, at point: CGPoint, clickCount: Int = 1) {
        h.layer.mouseDown(with: mouse(.leftMouseDown, at: point, in: h, clickCount: clickCount))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point, in: h, clickCount: clickCount))
    }

    private func textViews(_ h: Harness) -> [EditorTextView] {
        h.canvas.subviews.compactMap { $0 as? EditorTextView }
    }

    private func drag(
        _ h: Harness, from: CGPoint, to: CGPoint, shift: Bool = false, release: Bool = true
    ) {
        h.layer.mouseDown(with: mouse(.leftMouseDown, at: from, in: h, shift: shift))
        h.layer.mouseDragged(with: mouse(.leftMouseDragged, at: to, in: h, shift: shift))
        if release {
            h.layer.mouseUp(with: mouse(.leftMouseUp, at: to, in: h, shift: shift))
        }
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    @Test("a drag with a tool makes an annotation at the points of the image, not of the canvas")
    func drawing() throws {
        let h = harness()
        drag(h, from: point(100, 100), to: point(300, 200))

        let annotation = try #require(h.state.annotations.first)
        #expect(annotation.kind == .arrow)
        #expect(abs(annotation.start.x - 100) < 0.001 && abs(annotation.start.y - 100) < 0.001)
        #expect(abs(annotation.end.x - 300) < 0.001 && abs(annotation.end.y - 200) < 0.001)
        #expect(h.state.draft == nil)
    }

    @Test("what is being dragged is the draft until the mouse is up")
    func draft() {
        let h = harness(tool: .rectangle)
        drag(h, from: point(100, 100), to: point(300, 200), release: false)
        #expect(h.state.draft?.kind == .rectangle)
        #expect(h.state.annotations.isEmpty)

        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point(300, 200), in: h))
        #expect(h.state.draft == nil)
        #expect(h.state.annotations.count == 1)
    }

    @Test("holding shift makes the rectangle a square")
    func shift() throws {
        let h = harness(tool: .rectangle)
        drag(h, from: point(100, 100), to: point(300, 150), shift: true)

        let box = try #require(h.state.annotations.first).box
        #expect(abs(box.width - box.height) < 0.001)
        #expect(box.width > 0)
    }

    @Test("holding shift shows the square while the mouse is still down")
    func shiftWhileDragging() throws {
        let h = harness(tool: .rectangle)
        drag(h, from: point(100, 100), to: point(300, 150), shift: true, release: false)

        let box = try #require(h.state.draft).box
        #expect(abs(box.width - box.height) < 0.001)
        #expect(box.width > 0)
    }

    @Test("a click without a drag makes nothing")
    func click() {
        let h = harness()
        h.layer.mouseDown(with: mouse(.leftMouseDown, at: point(100, 100), in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point(100, 100), in: h))
        #expect(h.state.annotations.isEmpty)
    }

    @Test("a drag that starts in the border is held to the image")
    func border() throws {
        let h = harness()
        drag(h, from: point(-10, -10), to: point(100, 100))

        let annotation = try #require(h.state.annotations.first)
        #expect(annotation.start == CGPoint(x: 0, y: 0))
    }

    @Test("with the select tool a click selects what is under it, and a click on nothing lets go")
    func selecting() throws {
        let h = harness(tool: .rectangle)
        drag(h, from: point(100, 100), to: point(300, 200))
        h.state.selectTool(.select)
        #expect(h.state.selection == nil)

        h.layer.mouseDown(with: mouse(.leftMouseDown, at: point(200, 100), in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point(200, 100), in: h))
        #expect(h.state.selection == h.state.annotations.first?.id)

        h.layer.mouseDown(with: mouse(.leftMouseDown, at: point(600, 400), in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point(600, 400), in: h))
        #expect(h.state.selection == nil)
    }

    @Test("a drag with the select tool moves what it started on")
    func moving() throws {
        let h = harness(tool: .rectangle)
        drag(h, from: point(100, 100), to: point(300, 200))
        h.state.selectTool(.select)
        drag(h, from: point(200, 100), to: point(250, 160))

        let annotation = try #require(h.state.annotations.first)
        #expect(abs(annotation.box.minX - 150) < 0.001)
        #expect(abs(annotation.box.minY - 160) < 0.001)
        #expect(h.state.annotations.count == 1)
    }

    @Test("Escape in the middle of a drag takes the drag back, and the rest of it does nothing")
    func escapeInTheMiddle() {
        let h = harness()
        drag(h, from: point(100, 100), to: point(300, 200), release: false)
        h.state.escape()
        h.layer.mouseDragged(with: mouse(.leftMouseDragged, at: point(400, 300), in: h))
        h.layer.mouseUp(with: mouse(.leftMouseUp, at: point(400, 300), in: h))

        #expect(h.state.annotations.isEmpty)
        #expect(h.state.draft == nil)
    }

    @Test("while a copy or a save is going on the mouse does nothing")
    func busy() {
        let h = harness()
        h.state.beginExport()
        drag(h, from: point(100, 100), to: point(300, 200))
        #expect(h.state.annotations.isEmpty)
    }

    @Test("the first click on a window that is not the front one is already a click on the canvas")
    func firstMouse() {
        #expect(harness().layer.acceptsFirstMouse(for: nil))
    }

    @Test("the cursor under the mouse follows the tool and the handles")
    func cursor() {
        let h = harness(tool: .rectangle)
        #expect(h.layer.cursor(for: mouse(.mouseMoved, at: point(50, 50), in: h)) == .crosshair)

        drag(h, from: point(100, 100), to: point(300, 200))
        // The frame is 6 points out from the rectangle: 2 for its line and 4 of gap. The handles
        // are on its corners, and the edges are in the strips between it and the rectangle.
        #expect(
            h.layer.cursor(for: mouse(.mouseMoved, at: point(200, 94), in: h)) == .resizeVertical)
        #expect(
            h.layer.cursor(for: mouse(.mouseMoved, at: point(94, 150), in: h))
                == .resizeHorizontal)
        // The corners pull along a diagonal, each of the two ways.
        #expect(
            h.layer.cursor(for: mouse(.mouseMoved, at: point(94, 94), in: h))
                == .resizeTopLeftBottomRight)
        #expect(
            h.layer.cursor(for: mouse(.mouseMoved, at: point(306, 94), in: h))
                == .resizeTopRightBottomLeft)

        h.state.selectTool(.select)
        #expect(h.layer.cursor(for: mouse(.mouseMoved, at: point(50, 50), in: h)) == .arrow)

        // The ring of a pen, 4 points wide: the least ring there is.
        h.state.selectTool(.pen)
        #expect(
            h.layer.cursor(for: mouse(.mouseMoved, at: point(50, 50), in: h))
                == .brush(diameter: 8))

        h.state.selectTool(.text)
        #expect(h.layer.cursor(for: mouse(.mouseMoved, at: point(50, 50), in: h)) == .iBeam)
    }

    @Test(
        "where something over the canvas has the pointer, the pointer is the arrow, whatever the tool"
    )
    func cursorUnderWhatIsOverTheCanvas() {
        // A strip of the window that something else has, in the points of the window; it is set
        // when the canvas is there to say where that is.
        let strip = Strip()
        let tools: [EditorTool] = [.pen, .mosaic, .rectangle, .arrow, .text]
        for tool in tools {
            let h = harness(tool: tool, isCovered: { strip.rect.contains($0) })
            strip.rect = h.canvas.convert(CGRect(x: 100, y: 100, width: 200, height: 40), to: nil)
            let covered = strip.rect

            // The point of the picture (150, 96) is (174, 120) on the canvas, which has a border
            // of 24 points: in the middle of the strip.
            let under = mouse(.mouseMoved, at: point(150, 96), in: h)
            #expect(covered.contains(under.locationInWindow), "\(tool): the event is in the strip")
            #expect(h.layer.cursor(for: under) == .arrow, "\(tool) over it")

            // Anywhere else the tool has its own: not the arrow, with any of these.
            let away = mouse(.mouseMoved, at: point(600, 400), in: h)
            #expect(!covered.contains(away.locationInWindow))
            #expect(h.layer.cursor(for: away) != .arrow, "\(tool) elsewhere")
            #expect(
                h.layer.cursor(for: away)
                    == EditorCursor.at(CGPoint(x: 600, y: 400), in: h.state), "\(tool) as it was")
        }
    }

    @Test("with nothing over the canvas the cursor is the tool's everywhere, as it was")
    func cursorWithNothingOverTheCanvas() {
        let h = harness(tool: .pen)
        for spot in [point(150, 100), point(400, 250), point(790, 490)] {
            #expect(h.layer.cursor(for: mouse(.mouseMoved, at: spot, in: h)) == .brush(diameter: 8))
        }
    }

    // MARK: Text

    @Test("a click with the text tool begins a text where it is, and the canvas shows its view")
    func beginningAText() throws {
        let h = harness(tool: .text)
        click(h, at: point(100, 80))

        #expect(h.state.isEditingText)
        #expect(h.state.annotations.isEmpty)
        let view = try #require(textViews(h).first)
        let box = try #require(h.state.textEditing).annotation.box
        #expect(box.origin == point(100, 80))
        #expect(view.frame == box.offsetBy(dx: Self.padding, dy: Self.padding))
    }

    @Test("the first click of a double click is not a double click, the second one is")
    func doubleClick() throws {
        let h = harness(tool: .text)
        click(h, at: point(100, 80))
        h.state.textChanged(to: "Hello")
        h.state.endTextEditing()
        h.state.selectTool(.select)

        // Taken for a click: it selects the text.
        click(h, at: point(110, 90))
        #expect(!h.state.isEditingText)
        #expect(h.state.selection == h.state.annotations.first?.id)

        click(h, at: point(110, 90), clickCount: 2)
        #expect(h.state.isEditingText)
        #expect(textViews(h).first?.string == "Hello")
    }

    @Test("a click outside the text view ends the typing, and is a click on the canvas")
    func clickingOutside() {
        let h = harness(tool: .text)
        click(h, at: point(100, 80))
        h.state.textChanged(to: "First")

        click(h, at: point(500, 300))

        // The first text stays, and the click began another.
        #expect(h.state.annotations.map(\.text) == ["First"])
        #expect(h.state.textEditing?.annotation.start == point(500, 300))
        #expect(textViews(h).count == 1)
    }

    @Test(
        "a click on the canvas ends a number that is being typed in the panel, and is a click on the canvas"
    )
    func clickingTheCanvasEndsAField() throws {
        _ = NSApplication.shared
        let h = harness(tool: .rectangle)
        // A window that is never shown: it only has a first responder to keep.
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1_200, height: 900), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let content = try #require(window.contentView)
        h.canvas.frame.origin = .zero
        content.addSubview(h.canvas)
        let field = NSTextField(frame: CGRect(x: 900, y: 800, width: 60, height: 22))
        content.addSubview(field)
        #expect(window.makeFirstResponder(field))
        #expect((window.firstResponder as? NSTextView)?.isFieldEditor == true)

        drag(h, from: point(100, 100), to: point(300, 200))

        // The field is not the keyboard's any more: the window is, as after a click on a control.
        #expect((window.firstResponder as? NSTextView)?.isFieldEditor != true)
        #expect(h.state.annotations.count == 1)
    }

    @Test("a click on the canvas with no field typed in leaves the first responder alone")
    func clickingTheCanvasWithNoField() throws {
        _ = NSApplication.shared
        let h = harness(tool: .rectangle)
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1_200, height: 900), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let content = try #require(window.contentView)
        content.addSubview(h.canvas)
        let other = NSView(frame: CGRect(x: 900, y: 800, width: 60, height: 22))
        other.wantsLayer = true
        content.addSubview(other)
        let before = window.firstResponder

        drag(h, from: point(100, 100), to: point(300, 200))

        #expect(window.firstResponder === before)
        #expect(h.state.annotations.count == 1)
    }
}
