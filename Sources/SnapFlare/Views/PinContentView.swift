import AppKit
import SwiftUI

/// The AppKit side of a pin: the content of its panel.
///
/// It hosts `PinView`, which only draws, and handles everything the mouse does: hover, the unpin
/// button, moving the pin, resizing it by a corner or stretching it by an edge, zooming it with a
/// pinch or with command and the wheel, the drag out, and the menu of a right click. A panel that
/// never becomes key is not a place for SwiftUI's own hover and buttons, so every event goes to
/// this view and none to the hosted one (the same as the thumbnail, `ThumbnailContentView`).
///
/// The view does not own the window. Where the pin is, how to set it, where the pointer is and
/// which displays there are come in as closures, so that the arithmetic of a gesture is the pure
/// functions of `PinGeometry`, `PinResizing` and `PinControls` and the tests can run it on a pin
/// that is a rectangle in a made-up world. Moving never asks the window server anything: the
/// pointer's position is read from the events (F-105, assumption 25).
@MainActor
final class PinContentView: NSView, NSDraggingSource, NSViewToolTipOwner {
    // MARK: What the owner provides

    /// The frame of the pin on the screen.
    var frameOnScreen: () -> NSRect = { .zero }
    /// Sets the frame of the pin on the screen.
    var setFrameOnScreen: (NSRect) -> Void = { _ in }
    /// Where the pointer is on the screen. Read when an event arrives, never polled.
    var screenMouseLocation: () -> NSPoint = { NSEvent.mouseLocation }
    /// The displays there are now.
    var displays: @MainActor () -> [PinGeometry.Display] = PinContentView.screenDisplays
    /// The pixels per point of the display the pin is on.
    var backingScale: @MainActor () -> CGFloat = { NSScreen.main?.backingScaleFactor ?? 2 }
    /// How many pins there are, for the title of Unpin All.
    var unpinAllCount: () -> Int = { 1 }
    /// The language of the menu and the tooltips: the one of the app.
    var locale = Locale.current

    // MARK: What the view tells its owner

    /// The pin was pressed: it belongs in front of the others.
    var onPress: () -> Void = {}
    /// The unpin button or Unpin in the menu was used.
    var onUnpin: () -> Void = {}
    /// Unpin All in the menu was used.
    var onUnpinAll: () -> Void = {}
    /// Copy in the menu was used.
    var onCopy: () -> Void = {}
    /// The drag session began.
    var onDragBegan: () -> Void = {}
    /// The drag session ended. `accepted`: the destination took the copy.
    var onDragEnded: (_ accepted: Bool) -> Void = { _ in }
    /// Starts the drag session for the press that turned into a drag. Nil means the real one;
    /// tests replace it, because a real session needs the screen.
    var startDrag: ((NSEvent) -> Void)?

    // MARK: State

    /// What the pin looks like now. `PinView` draws it.
    private(set) var look = PinLook() {
        didSet {
            guard look != oldValue else { return }
            hostingView.rootView = LanguageRoot { PinView(picture: picture, look: look) }
        }
    }

    /// The cursor the pointer shows over the pin now.
    private(set) var cursor = PinCursor.openHand

    /// What a press became, which decides what the events after it do.
    private enum Gesture {
        /// A press on the unpin button, which unpins if it is released on it.
        case unpin
        /// A press that turns into a drag out once the pointer is 4 points away. `grip` is where
        /// on the picture that follows the pointer it is held, as a share of its size.
        case dragOut(start: NSPoint, grip: CGPoint)
        /// A press on the picture: the pin follows the pointer from where it was.
        case move(startFrame: NSRect, startMouse: NSPoint)
        /// A press on a corner: the corner across stays where it is, and so does the shape.
        case resize(corner: PinGeometry.Corner, startFrame: NSRect)
        /// A press on an edge: the edge across stays where it is, and the other side of the pin
        /// is not touched, so the picture is stretched.
        case stretch(edge: PinGeometry.Edge, startFrame: NSRect)
    }

    private var gesture: Gesture?

    /// The scale a zoom gesture would have without the snap to the actual size (see
    /// `PinResizing.zoomStep`); nil when no gesture has started, so that the next one starts from
    /// the scale the pin has.
    private var rawScale: CGFloat?
    private var lastScrollTime: TimeInterval = -.infinity
    private var percentTask: Task<Void, Never>?
    private var badgeTask: Task<Void, Never>?

    private let picture: PinPicture
    private let makePromise: () -> NSFilePromiseProvider
    private let hostingView: NSHostingView<LanguageRoot<PinView>>
    private var trackingArea: NSTrackingArea?

    /// A wheel that pauses for this long starts a new zoom gesture.
    private static let scrollGestureGap: TimeInterval = 0.3
    /// How long the percentage stays after the last change of the size.
    private static let percentDuration: Duration = .milliseconds(800)
    /// How long the badge of a drop that was taken stays.
    private static let badgeDuration: Duration = .milliseconds(1500)
    /// How opaque the picture that follows the pointer is.
    static let dragImageOpacity: CGFloat = 0.9

    /// - Parameters:
    ///   - picture: What the pin shows.
    ///   - makePromise: Called when a drag starts, to make what the drag carries.
    init(picture: PinPicture, makePromise: @escaping () -> NSFilePromiseProvider) {
        self.picture = picture
        self.makePromise = makePromise
        hostingView = NSHostingView(rootView: LanguageRoot { PinView(picture: picture) })
        super.init(frame: NSRect(origin: .zero, size: picture.imageSize))
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The displays as the system has them now.
    static func screenDisplays() -> [PinGeometry.Display] {
        NSScreen.screens.map { PinGeometry.Display(frame: $0.frame, visibleFrame: $0.visibleFrame) }
    }

    private var pinFrame: NSRect { frameOnScreen() }

    // MARK: Look

    /// The pin has just appeared where the selection was: its border breathes for a few seconds,
    /// so that the eye finds a pin that is exactly where the picture it was made from was
    /// (F-020). Whether the system asks for less motion is read now, once.
    func beginArrival(
        at moment: Date = Date(),
        reducesMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        look.arrival = PinArrival(startedAt: moment, reducesMotion: reducesMotion)
    }

    /// The pin is the source of a drag out: it stays where it is and is faded.
    func setDragSource(_ isSource: Bool) {
        look.isDragSource = isSource
    }

    /// Shows the badge of a drop that was taken. Showing it again starts the time over.
    func showDropBadge() {
        look.showsDropBadge = true
        badgeTask?.cancel()
        badgeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.badgeDuration)
            guard !Task.isCancelled else { return }
            self?.hideDropBadge()
        }
    }

    func hideDropBadge() {
        badgeTask?.cancel()
        look.showsDropBadge = false
    }

    private func showPercent(of frame: NSRect) {
        let percents = PinResizing.percents(of: frame, imageSize: picture.imageSize)
        var next = look
        next.percent = percents.width
        next.heightPercent = percents.height
        look = next
        percentTask?.cancel()
        percentTask = Task { [weak self] in
            try? await Task.sleep(for: Self.percentDuration)
            guard !Task.isCancelled else { return }
            self?.hidePercent()
        }
    }

    func hidePercent() {
        percentTask?.cancel()
        var next = look
        next.percent = nil
        next.heightPercent = nil
        look = next
    }

    /// Makes the controls follow where the pointer is, which no enter or exit event reports after
    /// a pin that was hidden comes back, a pin has grown under the pointer, or a move that the
    /// display did not allow.
    func refreshHover() {
        let hovering = pinFrame.contains(screenMouseLocation())
        guard hovering != look.isHovering else { return }
        look.isHovering = hovering
        if !hovering { look.zone = nil }
        // A tracking area made while the pointer is on the pin has to be told so, or it never
        // sends the exit.
        updateTrackingAreas()
    }

    // MARK: Events

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// The hosted view only draws, so every point inside the pin is this view's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        // `.mouseMoved` is for the lit corner and the cursor: a panel of an app that is not active
        // gets no cursor updates, so both follow the movement of the pointer. The cursor is set
        // all the same, but the system lets only the app in front change it (ADR-023).
        var options: NSTrackingArea.Options = [
            .activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect,
        ]
        // A tracking area made under a cursor that is already there would not send the exit.
        if look.isHovering { options.insert(.assumeInside) }
        let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        // While a button is held the press decides, and the release settles the hover.
        guard gesture == nil else { return }
        look.isHovering = true
        let point = convert(event.locationInWindow, from: nil)
        updateZone(at: point)
        updateCursor(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        guard gesture == nil else { return }
        look.isHovering = false
        look.zone = nil
        resetCursor()
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        updateZone(at: point)
        updateCursor(at: point)
    }

    override func mouseDown(with event: NSEvent) {
        // Control and a click is a right click on a Mac.
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        onPress()
        let point = convert(event.locationInWindow, from: nil)
        // A press means the pointer is on the pin, even if the enter event has not come yet.
        look.isHovering = true
        rawScale = nil
        switch PinControls.target(at: point, in: bounds) {
        case .unpin:
            gesture = .unpin
        case .dragHandle:
            gesture = .dragOut(start: point, grip: PinControls.handleGrip)
        case .corner(let corner):
            gesture = .resize(corner: corner, startFrame: pinFrame)
        case .edge(let edge):
            gesture = .stretch(edge: edge, startFrame: pinFrame)
        case .body:
            // The option key counts at the press: dragging out is a different gesture, not a
            // modifier of the move that could be started or dropped half way.
            if event.modifierFlags.contains(.option) {
                gesture = .dragOut(start: point, grip: PinControls.grip(at: point, in: bounds))
            } else {
                gesture = .move(startFrame: pinFrame, startMouse: screenMouseLocation())
                look.isMoving = true
            }
        }
        updateZone(at: point)
        updateCursor(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let gesture else { return }
        switch gesture {
        case .unpin:
            break
        case .dragOut(let start, let grip):
            let point = convert(event.locationInWindow, from: nil)
            guard ThumbnailGeometry.isDrag(from: start, to: point) else { return }
            // One drag out per press.
            self.gesture = nil
            beginDragOut(with: event, at: point, grip: grip)
        case .move(let startFrame, let startMouse):
            let mouse = screenMouseLocation()
            let moved = startFrame.offsetBy(
                dx: mouse.x - startMouse.x, dy: mouse.y - startMouse.y)
            place(moved, on: display(at: mouse))
        case .resize(let corner, let startFrame):
            let mouse = screenMouseLocation()
            let display = display(at: mouse)
            let shape = PinResizing.shape(of: startFrame, imageSize: picture.imageSize)
            let resized = PinResizing.frame(
                startFrame, imageSize: picture.imageSize, dragging: corner, to: mouse,
                range: scaleRange(on: display, shape: shape), ceiling: ceiling(on: display))
            showPercent(of: place(resized, on: display))
        case .stretch(let edge, let startFrame):
            let mouse = screenMouseLocation()
            let display = display(at: mouse)
            let stretched = PinResizing.frame(
                startFrame, imageSize: picture.imageSize, dragging: edge, to: mouse,
                usable: usableSize(on: display), ceiling: ceiling(on: display))
            showPercent(of: place(stretched, on: display))
        }
    }

    override func mouseUp(with event: NSEvent) {
        let ended = gesture
        gesture = nil
        rawScale = nil
        look.isMoving = false
        let point = convert(event.locationInWindow, from: nil)
        // Released where it was pressed, so moving off the button before letting go cancels it.
        if case .unpin? = ended, PinControls.target(at: point, in: bounds) == .unpin {
            onUnpin()
        }
        // The pointer may be off the pin now: it could not follow all the way, and no exit event
        // came while the button was held.
        refreshHover()
        updateZone(at: point)
        updateCursor(at: point)
    }

    // MARK: Cursor and the lit corner or edge

    /// Lights up the corner or the edge under the pointer. The pointer of an app that is not in
    /// front cannot change into a resize cursor, so the border shows where a press would take
    /// hold (ADR-023). While one is dragged it stays the one that was pressed, wherever the
    /// pointer is.
    private func updateZone(at point: NSPoint) {
        switch gesture {
        case .resize(let corner, _)?:
            look.zone = .corner(corner)
        case .stretch(let edge, _)?:
            look.zone = .edge(edge)
        case nil:
            let target = PinControls.target(at: point, in: bounds)
            look.zone = look.isHovering && target.resizes ? target : nil
        default:
            look.zone = nil
        }
    }

    private func updateCursor(at point: NSPoint) {
        switch gesture {
        case .move?: cursor = .closedHand
        case .resize(let corner, _)?: cursor = .resize(corner)
        case .stretch(let edge, _)?: cursor = .resizeEdge(edge)
        default:
            cursor = PinCursor.cursor(
                over: PinControls.target(at: point, in: bounds), isMoving: false)
        }
        // Without a window this is a test, and a cursor needs the screen.
        if window != nil { cursor.nsCursor.set() }
    }

    /// The pointer left the pin: the arrow again, which nothing else sets for a pin that is not
    /// in an app that is active. Whatever is under the pointer now sets its own as it moves.
    private func resetCursor() {
        cursor = .arrow
        if window != nil { NSCursor.arrow.set() }
    }

    // MARK: Moving and resizing

    /// Sets the frame of the pin, held to where a pin may be on `display`, and has the picture made
    /// to fit if the size changed. Returns the frame the pin has now.
    @discardableResult
    private func place(_ frame: NSRect, on display: PinGeometry.Display?) -> NSRect {
        let placed = display.map { PinGeometry.constrained(frame, to: $0.visibleFrame) } ?? frame
        let before = pinFrame
        setFrameOnScreen(placed)
        if placed.size != before.size {
            picture.fit(displaySize: placed.size, backingScale: backingScale())
        }
        return placed
    }

    /// The display the pointer is on, which decides what the pin may be.
    private func display(at point: NSPoint) -> PinGeometry.Display? {
        PinGeometry.display(at: point, in: displays())
    }

    /// The room a pin has on `display`: its usable area. Without a display (one was just
    /// unplugged) there is nothing to be held to.
    private func usableSize(on display: PinGeometry.Display?) -> CGSize {
        display?.visibleFrame.size ?? CGSize(width: 1e6, height: 1e6)
    }

    /// How high the top of a pin may go on `display`: the top of its usable area, under the menu
    /// bar. A drag of a corner or an edge stops there instead of leaving it to `place`, which would
    /// push the whole pin down and move the corner or the edge that is meant to stay. Without a
    /// display there is nothing to be held to.
    private func ceiling(on display: PinGeometry.Display?) -> CGFloat {
        display?.visibleFrame.maxY ?? .infinity
    }

    /// The scales a pin of this `shape` can have on `display`.
    private func scaleRange(
        on display: PinGeometry.Display?, shape: CGSize
    ) -> ClosedRange<CGFloat> {
        PinGeometry.scaleRange(imageSize: shape, usable: usableSize(on: display))
    }

    // MARK: Zooming

    override func scrollWheel(with event: NSEvent) {
        // The wheel alone is for what is under the pin, which the pin does not take away. What is
        // left of a flick after the fingers have lifted does not zoom either.
        guard event.modifierFlags.contains(.command), event.momentumPhase.isEmpty else { return }
        let delta = event.scrollingDeltaY
        guard delta != 0 else { return }
        if event.phase.contains(.began)
            || event.timestamp - lastScrollTime > Self.scrollGestureGap
        {
            rawScale = nil
        }
        lastScrollTime = event.timestamp
        zoom(by: PinResizing.scrollFactor(deltaY: delta, precise: event.hasPreciseScrollingDeltas))
    }

    override func magnify(with event: NSEvent) {
        magnified(by: event.magnification, phase: event.phase)
    }

    /// A step of a pinch: `magnification` is what it adds to the scale.
    func magnified(by magnification: CGFloat, phase: NSEvent.Phase) {
        if phase.contains(.began) { rawScale = nil }
        zoom(by: PinResizing.pinchFactor(magnification: magnification))
        if phase.contains(.ended) || phase.contains(.cancelled) { rawScale = nil }
    }

    /// Zooms the pin by `factor`, about the point under the pointer.
    private func zoom(by factor: CGFloat) {
        let frame = pinFrame
        let mouse = screenMouseLocation()
        let display = display(at: mouse)
        let current = PinResizing.scale(of: frame, imageSize: picture.imageSize)
        let shape = PinResizing.shape(of: frame, imageSize: picture.imageSize)
        let step = PinResizing.zoomStep(
            rawScale: rawScale ?? current, factor: factor,
            in: scaleRange(on: display, shape: shape),
            snaps: !PinResizing.isStretched(frame, imageSize: picture.imageSize))
        rawScale = step.rawScale
        let zoomed = PinResizing.frame(
            frame, imageSize: picture.imageSize, scaledTo: step.scale, about: mouse)
        showPercent(of: place(zoomed, on: display))
    }

    // MARK: Menu

    /// The menu of a right click.
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item(PinText.copyTitle(locale: locale), #selector(copyFromMenu)))
        menu.addItem(item(PinText.actualSizeTitle(locale: locale), #selector(actualSizeFromMenu)))
        menu.addItem(.separator())
        menu.addItem(item(PinText.unpinTitle(locale: locale), #selector(unpinFromMenu)))
        menu.addItem(
            item(
                PinText.unpinAllTitle(count: unpinAllCount(), locale: locale),
                #selector(unpinAllFromMenu)))
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }

    override func rightMouseDown(with event: NSEvent) {
        onPress()
        // Without a window this is a test, and a menu needs the screen.
        guard window != nil else { return }
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
    }

    @objc private func copyFromMenu(_ sender: Any?) { onCopy() }

    @objc private func unpinFromMenu(_ sender: Any?) { onUnpin() }

    @objc private func unpinAllFromMenu(_ sender: Any?) { onUnpinAll() }

    @objc private func actualSizeFromMenu(_ sender: Any?) {
        let frame = pinFrame
        let center = NSPoint(x: frame.midX, y: frame.midY)
        let display = display(at: center)
        rawScale = nil
        // The actual size has the shape of the screenshot, whatever the pin has now.
        let actual = PinResizing.actualSize(
            frame, imageSize: picture.imageSize,
            range: scaleRange(on: display, shape: picture.imageSize))
        showPercent(of: place(actual, on: display))
    }

    // MARK: Tooltips

    override func layout() {
        super.layout()
        removeAllToolTips()
        if !bounds.isEmpty { addToolTip(bounds, owner: self, userData: nil) }
    }

    /// The tooltip for what is under the pointer: the unpin button and the handle say what they
    /// are; the border and the picture say nothing.
    func toolTip(at point: NSPoint) -> String {
        switch PinControls.target(at: point, in: bounds) {
        case .unpin: PinText.unpinHelp(locale: locale)
        case .dragHandle: PinText.dragOutHelp(locale: locale)
        case .corner, .edge, .body: ""
        }
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        toolTip(at: point)
    }

    // MARK: Drag out

    private func beginDragOut(with event: NSEvent, at point: NSPoint, grip: CGPoint) {
        // The pin stays where it is while a copy of its picture is carried away. No enter or exit
        // events arrive during a drag, so the end of the drag sets the look again.
        look.isHovering = false
        if let startDrag {
            startDrag(event)
        } else {
            let item = makeDragItem(promise: makePromise(), pointer: point, grip: grip)
            beginDraggingSession(with: [item], event: event, source: self)
        }
    }

    /// What the drag carries and what follows the pointer: the promise of the file, and the
    /// picture of the pin, at most 240 points on its long side, held at `grip` under the
    /// `pointer`.
    func makeDragItem(
        promise: NSFilePromiseProvider, pointer: NSPoint, grip: CGPoint
    ) -> NSDraggingItem {
        let size = PinControls.dragImageSize(for: bounds.size)
        let item = NSDraggingItem(pasteboardWriter: promise)
        item.setDraggingFrame(
            PinControls.dragImageFrame(size: size, pointer: pointer, holding: grip),
            contents: dragImage(size: size))
        return item
    }

    /// The picture of the pin at `size` points, 90% opaque.
    func dragImage(size: CGSize) -> NSImage {
        let scale = backingScale()
        let copy = PinPicture.copy(
            of: picture.image, width: max(1, Int((size.width * scale).rounded())),
            height: max(1, Int((size.height * scale).rounded())), opacity: Self.dragImageOpacity)
        return copy.map { NSImage(cgImage: $0, size: size) } ?? NSImage(size: size)
    }

    /// A drag out only ever copies: nothing is moved or deleted, wherever it is dropped.
    static func sourceOperationMask(for context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    /// The pin looks hovered only if the pointer is on it: no enter or exit events arrive while a
    /// drag session runs. `accepted` is whether the destination took the copy.
    func dragEnded(operation: NSDragOperation, cursorInside: Bool) {
        look.isHovering = cursorInside
        onDragEnded(!operation.isEmpty)
    }

    func dragBegan() {
        onDragBegan()
    }

    private func isInside(screenPoint: NSPoint) -> Bool {
        pinFrame.contains(screenPoint)
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        Self.sourceOperationMask(for: context)
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        dragBegan()
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        dragEnded(operation: operation, cursorInside: isInside(screenPoint: screenPoint))
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
