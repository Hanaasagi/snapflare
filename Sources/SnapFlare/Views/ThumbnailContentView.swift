import AppKit
import SwiftUI

/// The AppKit side of the thumbnail: the content of its panel.
///
/// It hosts `ThumbnailView`, which only draws, and handles everything the mouse does: hover, the
/// pin and close buttons, a click, and the drag out. A panel that never becomes key is not a place for
/// SwiftUI's own hover and buttons, so every event goes to this view and none to the hosted one.
@MainActor
final class ThumbnailContentView: NSView, NSDraggingSource, NSViewToolTipOwner {
    /// The cursor entered or left the thumbnail.
    var onHoverChanged: (Bool) -> Void = { _ in }
    /// The close button was clicked.
    var onClose: () -> Void = {}
    /// The pin button was clicked: the thumbnail goes to a pin (F-105).
    var onPin: () -> Void = {}
    /// The thumbnail was clicked: a press and a release on it, with no drag in between.
    var onClick: () -> Void = {}
    /// The drag session began.
    var onDragBegan: () -> Void = {}
    /// The drag session ended. `accepted`: the destination took the copy. `cursorInside`: the
    /// cursor is over the thumbnail now.
    var onDragEnded: (_ accepted: Bool, _ cursorInside: Bool) -> Void = { _, _ in }
    /// Starts the drag session for the press that turned into a drag. Nil means the real one;
    /// tests replace it, because a real session needs the screen.
    var startDrag: ((NSEvent) -> Void)?
    /// The language of the tooltip: the one of the app.
    var locale = Locale.current

    private(set) var isHovering = false

    private let shot: Shot
    private let makePromise: () -> NSFilePromiseProvider
    private let hostingView: NSHostingView<LanguageRoot<ThumbnailView>>
    private var trackingArea: NSTrackingArea?
    private var pressStart: NSPoint?
    private var pressedButton: Button?
    private var dragStarted = false

    private enum Button {
        case close
        case pin
    }

    /// - Parameters:
    ///   - shot: The screenshot to show.
    ///   - makePromise: Called when a drag starts, to make what the drag carries.
    init(shot: Shot, makePromise: @escaping () -> NSFilePromiseProvider) {
        self.shot = shot
        self.makePromise = makePromise
        hostingView = NSHostingView(rootView: LanguageRoot { ThumbnailView(shot: shot) })
        let size = ThumbnailGeometry.boxSize(for: shot.pointSize)
        super.init(frame: NSRect(origin: .zero, size: size))
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Changes how the thumbnail looks, without reporting it to `onHoverChanged`. The owner uses
    /// it to say the cursor was already on the thumbnail when it appeared.
    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        hostingView.rootView = LanguageRoot { ThumbnailView(shot: shot, isHovering: hovering) }
    }

    // MARK: Events

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// The hosted view only draws, so every point inside the thumbnail is this view's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        var options: NSTrackingArea.Options = [
            .activeAlways, .mouseEnteredAndExited, .inVisibleRect,
        ]
        // A tracking area made under a cursor that is already there would not send the exit.
        if isHovering { options.insert(.assumeInside) }
        let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        setHovering(true)
        onHoverChanged(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovering(false)
        onHoverChanged(false)
    }

    /// The button under `point`. They are there only while the cursor is on the thumbnail.
    private func button(at point: NSPoint) -> Button? {
        guard isHovering else { return nil }
        if ThumbnailGeometry.closeButtonHitArea(in: bounds).contains(point) { return .close }
        if ThumbnailGeometry.pinButtonHitArea(in: bounds).contains(point) { return .pin }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pressStart = point
        dragStarted = false
        pressedButton = button(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressStart, pressedButton == nil, !dragStarted else { return }
        guard ThumbnailGeometry.isDrag(from: start, to: convert(event.locationInWindow, from: nil))
        else { return }
        dragStarted = true
        // The thumbnail stays where it is while a copy of it is carried away, and looks as it
        // does at rest. No enter or exit events arrive during a drag, so the end of the drag
        // sets the look again.
        setHovering(false)
        if let startDrag {
            startDrag(event)
        } else {
            beginDragSession(with: event)
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressStart = nil
            pressedButton = nil
        }
        guard pressStart != nil, !dragStarted else { return }
        let point = convert(event.locationInWindow, from: nil)
        // A button counts when the release is on it as well: moving off it cancels the press.
        switch pressedButton {
        case .close?:
            if ThumbnailGeometry.closeButtonHitArea(in: bounds).contains(point) { onClose() }
        case .pin?:
            if ThumbnailGeometry.pinButtonHitArea(in: bounds).contains(point) { onPin() }
        case nil:
            if bounds.contains(point) { onClick() }
        }
    }

    // MARK: Tooltips

    override func layout() {
        super.layout()
        removeAllToolTips()
        if !bounds.isEmpty { addToolTip(bounds, owner: self, userData: nil) }
    }

    /// The tooltip for what is under the cursor: the pin button says what it does; the rest of the
    /// thumbnail, and the close button, say nothing.
    func toolTip(at point: NSPoint) -> String {
        ThumbnailGeometry.pinButtonHitArea(in: bounds).contains(point)
            ? PinText.pinButtonHelp(locale: locale) : ""
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        toolTip(at: point)
    }

    // MARK: Drag out

    /// What the drag carries and what follows the cursor: the promise of the file, and the
    /// picture of the thumbnail without its badge, shown where the thumbnail is.
    func makeDragItem(promise: NSFilePromiseProvider) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: promise)
        item.setDraggingFrame(bounds, contents: dragImage())
        return item
    }

    private func dragImage() -> NSImage {
        let renderer = ImageRenderer(content: ThumbnailPicture(shot: shot))
        renderer.scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        return renderer.nsImage ?? NSImage(size: bounds.size)
    }

    private func beginDragSession(with event: NSEvent) {
        let item = makeDragItem(promise: makePromise())
        beginDraggingSession(with: [item], event: event, source: self)
    }

    /// A drag out only ever copies: nothing is moved or deleted, wherever it is dropped.
    static func sourceOperationMask(for context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    /// Reports the end of a drag, and makes the thumbnail look hovered only if the cursor is on
    /// it: no enter or exit events arrive while a drag session runs.
    func dragEnded(operation: NSDragOperation, cursorInside: Bool) {
        setHovering(cursorInside)
        onDragEnded(!operation.isEmpty, cursorInside)
    }

    private func isInside(screenPoint: NSPoint) -> Bool {
        guard let window else { return false }
        return bounds.contains(convert(window.convertPoint(fromScreen: screenPoint), from: nil))
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        Self.sourceOperationMask(for: context)
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragBegan()
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        dragEnded(operation: operation, cursorInside: isInside(screenPoint: screenPoint))
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
