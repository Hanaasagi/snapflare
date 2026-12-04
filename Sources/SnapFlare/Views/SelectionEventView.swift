import AppKit

#if DEBUG
    import os

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")
#endif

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

    /// Sets a cursor. Whether it takes is for the system to say: it only lets the app in front
    /// change the cursor (ADR-017), so a cursor set before this app is in front is lost. A test
    /// replaces it to see what was set, for a real cursor needs the screen.
    var applyCursor: (NSCursor) -> Void = { $0.set() }

    /// What `watchActivation(in:queue:)` set going. Letting go of it, which stopping does and a
    /// view that goes away does too, takes the observer out of the center.
    private final class ActivationWatch {
        private let center: NotificationCenter
        private let token: any NSObjectProtocol

        init(center: NotificationCenter, token: any NSObjectProtocol) {
            self.center = center
            self.token = token
        }

        deinit { center.removeObserver(token) }
    }

    private var activation: ActivationWatch?

    /// Sets the crosshair, in region mode. Window mode leaves the cursor alone.
    ///
    /// A region session shows the overlay first and asks for the front after, and the system only
    /// lets the app in front change the cursor. The crosshair that the cursor rect and the cursor
    /// update set before the app is in front is lost, and nothing sets it again while the mouse
    /// stays in the one view that covers the display. That is the likely reason why the cursor
    /// was now and then what the app before had made it (L4 of M7.2, 2026-12-04; the log of a
    /// developer build says what the cursor was). It is set again when the app becomes the one in
    /// front and with every mouse event, so whichever comes after the front is taken puts it
    /// right.
    func keepCrosshair() {
        guard showsCrosshair else { return }
        applyCursor(.crosshair)
    }

    /// Sets the crosshair again each time the app becomes the one in front, until
    /// `stopWatchingActivation()`. A view for window mode never does: it sets no cursor.
    ///
    /// - Parameters:
    ///   - center: Where the app's own notifications are posted.
    ///   - queue: Where the notification is handled. Tests pass nil to have it handled in the
    ///     thread that posts it.
    func watchActivation(
        in center: NotificationCenter = .default, queue: OperationQueue? = .main
    ) {
        guard showsCrosshair else { return }
        let token = center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: queue
        ) { [weak self] _ in
            // The queue is the main queue, or the posting thread, which is the main one in tests.
            MainActor.assumeIsolated {
                #if DEBUG
                    log.info(
                        """
                        the app became the one in front; until now the system's cursor was \
                        \(Self.systemCursorKind(), privacy: .public)
                        """)
                #endif
                self?.keepCrosshair()
            }
        }
        // Replaces an earlier watch, which takes its observer out of the center as it goes.
        activation = ActivationWatch(center: center, token: token)
    }

    /// Stops what `watchActivation(in:queue:)` started. Does nothing when nothing was started.
    func stopWatchingActivation() {
        activation = nil
    }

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
            applyCursor(.crosshair)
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
        keepCrosshair()
        onInput(.mouseMoved(globalPoint(of: event)))
    }

    override func mouseDown(with event: NSEvent) {
        keepCrosshair()
        // A click with Control held is a right click, which gives up.
        if event.modifierFlags.contains(.control) {
            onInput(.rightMouseDown)
        } else {
            onInput(.mouseDown(globalPoint(of: event)))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        keepCrosshair()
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

#if DEBUG
    extension SelectionEventView {
        /// What the system's cursor is just now, as far as the cursors this app sets go. For the
        /// log of a developer build only (ADR-011): the crosshair that now and then is not there
        /// shows in it, with the moment it was seen.
        static func systemCursorKind() -> String {
            guard let system = NSCursor.currentSystem else { return "not reported" }
            func isSystem(_ cursor: NSCursor) -> Bool {
                cursor.hotSpot == system.hotSpot && cursor.image.size == system.image.size
            }
            if isSystem(.crosshair) { return "the crosshair" }
            if isSystem(.arrow) { return "the arrow" }
            return "another one (hot spot \(system.hotSpot), \(system.image.size))"
        }
    }
#endif
