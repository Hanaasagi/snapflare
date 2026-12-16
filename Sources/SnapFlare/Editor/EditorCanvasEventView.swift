import AppKit

/// The transparent layer over the canvas that takes the mouse (F-005). It turns the events into
/// points of the image for `EditorState`, which decides what they do, and it sets the cursor.
///
/// The cursor is its alone to set, over the whole canvas, also where another view lies over the
/// canvas: a tracking area hears the mouse move under a view that covers it, so a view that
/// wants the arrow there says so through `isCovered`, and does not set a cursor of its own.
///
/// Keys are not its business: the window handles them itself, with whatever has the focus.
final class EditorCanvasEventView: NSView {
    private let state: EditorState
    /// Whether something over the canvas has the pointer at a point of the window.
    private let isCovered: @MainActor (CGPoint) -> Bool
    private var tracking: NSTrackingArea?

    init(
        state: EditorState, isCovered: @escaping @MainActor (CGPoint) -> Bool = { _ in false }
    ) {
        self.state = state
        self.isCovered = isCovered
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The same geometry as the canvas under it: the origin at the top left.
    override var isFlipped: Bool { true }

    /// A click on a window that is not the front one is a click on the canvas as well.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: The mouse

    override func mouseDown(with event: NSEvent) {
        // A number that is being typed in the panel of the decoration is ended by a click on the
        // canvas, as it is by a click on another control: it counts, and the keyboard is the
        // window's again. The canvas takes no focus of its own.
        if let window, (window.firstResponder as? NSTextView)?.isFieldEditor == true {
            window.makeFirstResponder(nil)
        }
        state.pointerDown(at: imagePoint(of: event), clickCount: event.clickCount)
    }

    override func mouseDragged(with event: NSEvent) {
        state.pointerDragged(
            to: imagePoint(of: event), constrained: isConstraining(event),
            centered: isCentering(event))
    }

    override func mouseUp(with event: NSEvent) {
        state.pointerUp(
            at: imagePoint(of: event), constrained: isConstraining(event),
            centered: isCentering(event))
    }

    /// Shift keeps an arrow on a multiple of 45°, a shape square, and a handle that pulls a box
    /// in the proportions it had.
    private func isConstraining(_ event: NSEvent) -> Bool {
        event.modifierFlags.contains(.shift)
    }

    /// Option makes a handle work from the middle of the shape: the other side moves the other
    /// way.
    private func isCentering(_ event: NSEvent) -> Bool {
        event.modifierFlags.contains(.option)
    }

    /// Where the mouse is, in image points: the canvas has a border around the frame, and the
    /// frame is the part of the image that is kept, with the margin of its decoration if that is
    /// shown.
    private func imagePoint(of event: NSEvent) -> CGPoint {
        EditorCanvasGeometry.imagePoint(
            forCanvasPoint: convert(event.locationInWindow, from: nil), picture: state.frame)
    }

    // MARK: The cursor

    /// The cursor for where `event` is: the arrow under what is over the canvas and has the
    /// pointer, and the tool's everywhere else.
    func cursor(for event: NSEvent) -> EditorCursor {
        if isCovered(event.locationInWindow) { return .arrow }
        return EditorCursor.at(imagePoint(of: event), in: state)
    }

    override func mouseMoved(with event: NSEvent) {
        // The handle that the mouse is on is drawn larger; not one that is under what covers the
        // canvas.
        if isCovered(event.locationInWindow) {
            state.pointerLeft()
        } else {
            state.pointerMoved(to: imagePoint(of: event))
        }
        cursor(for: event).cursor.set()
    }

    override func mouseExited(with event: NSEvent) {
        state.pointerLeft()
    }

    override func cursorUpdate(with event: NSEvent) {
        cursor(for: event).cursor.set()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [
                .mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow,
                .inVisibleRect,
            ], owner: self)
        addTrackingArea(area)
        tracking = area
    }
}
