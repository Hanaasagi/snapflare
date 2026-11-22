import AppKit

/// The transparent view over the picture of one display, which takes everything the mouse does
/// during a selection session and passes it on in global coordinates (F-001, F-002).
///
/// `SelectionPictureView` underneath only draws. As with the thumbnail and the recent screenshots,
/// the events go to a plain AppKit view and not to SwiftUI: the panel never activates the app in
/// window mode, and a view that has no state of its own cannot get the events wrong.
@MainActor
final class SelectionEventView: NSView {
    /// What the mouse did, in AppKit's global coordinates.
    var onInput: @MainActor (SelectionInput) -> Void = { _ in }

    /// The bottom left corner of the display in global coordinates. A point in this view is
    /// counted from the same corner.
    private let displayOrigin: CGPoint
    /// Region mode shows a crosshair. Window mode leaves the cursor alone: the system only lets
    /// the app in front change it, and window mode does not take the front.
    private let showsCrosshair: Bool
    private var trackingArea: NSTrackingArea?

    /// - Parameters:
    ///   - size: The size of the display in points.
    ///   - displayOrigin: Where the bottom left corner of the display is, in global coordinates.
    init(size: CGSize, displayOrigin: CGPoint, showsCrosshair: Bool) {
        self.displayOrigin = displayOrigin
        self.showsCrosshair = showsCrosshair
        super.init(frame: CGRect(origin: .zero, size: size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - View behavior

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// Every point of the display is this view's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
    }

    override func resetCursorRects() {
        if showsCrosshair { addCursorRect(bounds, cursor: .crosshair) }
    }

    override func cursorUpdate(with event: NSEvent) {
        if showsCrosshair {
            NSCursor.crosshair.set()
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // MARK: - Events

    override func mouseMoved(with event: NSEvent) {
        onInput(.mouseMoved(globalPoint(of: event)))
    }

    override func mouseDown(with event: NSEvent) {
        // A click with Control held is a right click, which gives up.
        if event.modifierFlags.contains(.control) {
            onInput(.rightMouseDown)
        } else {
            onInput(.mouseDown(globalPoint(of: event)))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        onInput(.mouseDragged(globalPoint(of: event)))
    }

    override func mouseUp(with event: NSEvent) {
        onInput(.mouseUp(globalPoint(of: event)))
    }

    override func rightMouseDown(with event: NSEvent) {
        onInput(.rightMouseDown)
    }

    // The rest of the right button and the other buttons do nothing. They are taken here so that
    // they do not travel up the responder chain.

    override func rightMouseDragged(with event: NSEvent) {}

    override func rightMouseUp(with event: NSEvent) {}

    override func otherMouseDown(with event: NSEvent) {}

    override func otherMouseDragged(with event: NSEvent) {}

    override func otherMouseUp(with event: NSEvent) {}

    /// Keys do nothing here, and are not passed on, because a key nobody handles beeps. Esc is
    /// not read from here: it is a global hot key for the length of the session.
    override func keyDown(with event: NSEvent) {}

    /// Where the event happened, in global coordinates. A drag that goes past the edge of the
    /// display gives a point past it; the model clamps it.
    private func globalPoint(of event: NSEvent) -> CGPoint {
        let local = convert(event.locationInWindow, from: nil)
        return CGPoint(x: local.x + displayOrigin.x, y: local.y + displayOrigin.y)
    }
}
