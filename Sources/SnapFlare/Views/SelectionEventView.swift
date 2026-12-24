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
    private var ownAreas: [NSTrackingArea] = []

    /// Holds the crosshair, in region mode: the system takes a cursor that is set once back at the
    /// start of the session (`CursorKeeper`).
    private let cursorKeeper: CursorKeeper

    /// Lets go of the crosshair, when the session is over.
    func releaseCursor() {
        cursorKeeper.release()
    }

    /// Holds the crosshair as the overlay goes up, without waiting for the system to say that the
    /// cursor may have changed.
    ///
    /// The cursor update comes when the pointer enters the view, or when the app becomes the one
    /// in front with the pointer in it. A session started by the shortcut gets the second one: the
    /// app was in the background and takes the front. A session started from the menu bar's menu
    /// gets neither — the app is already the one in front, because the menu made it so, and the
    /// pointer is at rest where the item was clicked. Nothing then ever set the crosshair, and the
    /// arrow stayed until the pointer moved. So the hold starts here too; the keeper sets it again
    /// for a moment, which covers an activation that has not landed yet.
    func beginCursor() {
        guard showsCrosshair else { return }
        cursorKeeper.hold(.crosshair)
    }

    /// - Parameters:
    ///   - size: The size of the display in points.
    ///   - displayOrigin: Where the bottom left corner of the display is, in global coordinates.
    ///   - cursorKeeper: What sets the crosshair. A test passes one with its own timer.
    init(
        size: CGSize, displayOrigin: CGPoint, showsCrosshair: Bool,
        cursorKeeper: CursorKeeper = CursorKeeper()
    ) {
        self.displayOrigin = displayOrigin
        self.showsCrosshair = showsCrosshair
        self.cursorKeeper = cursorKeeper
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

    /// The system says that the cursor may have changed: the pointer came into the view, or the
    /// app became the one in front with the pointer in it. Region mode holds the crosshair; window
    /// mode leaves the cursor to the default.
    override func cursorUpdate(with event: NSEvent) {
        if showsCrosshair {
            cursorKeeper.hold(.crosshair)
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in ownAreas { removeTrackingArea(area) }
        // Moves in any state of the app: window mode never makes the app the one in front.
        let moves = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self,
            userInfo: nil)
        // The cursor update has an area of its own, for it does not go with `.activeAlways`
        // (NSTrackingArea.h: "Not supported for NSTrackingCursorUpdate"). Region mode makes the
        // app the active one, which is when the system sends it.
        let updates = NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .activeInActiveApp, .inVisibleRect], owner: self,
            userInfo: nil)
        ownAreas = [moves, updates]
        for area in ownAreas { addTrackingArea(area) }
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
