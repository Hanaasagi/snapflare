import AppKit
import SwiftUI

/// The AppKit side of a tile in the list of recent screenshots: a transparent view that lies on
/// top of the tile and handles everything the mouse does, and what VoiceOver and the tooltips say.
///
/// `RecentTileContent` underneath only draws. Hover, the three buttons, a click and the drag out are
/// taken here, with the same tracking area, hit areas and drag session as the thumbnail
/// (`ThumbnailContentView`), instead of relying on what SwiftUI's own hover and buttons do in the
/// window of a menu bar popover. Where the buttons are comes from `RecentTileGeometry`, the same
/// numbers the drawing uses.
@MainActor
final class RecentTileEventView: NSView, NSDraggingSource, NSViewToolTipOwner {
    /// The words of a tile, in the language of the app.
    struct Texts: Equatable {
        /// What VoiceOver says for the tile.
        var label: String
        /// The tooltip of the tile: its whole text, which does not always fit.
        var tooltip: String
        /// The name of the Edit button, for VoiceOver and its tooltip.
        var edit: String
        /// The name of the Copy button, for VoiceOver and its tooltip. "Copied" for a moment after
        /// a copy.
        var copy: String
        /// The name of the Delete button for VoiceOver.
        var delete: String
        /// The tooltip of the Delete button, which also says what happens to the saved file.
        var deleteTooltip: String
    }

    /// What the view tells its owner, and what it asks of it.
    struct Handlers {
        /// The cursor entered or left the tile, or a drag took it away.
        var hoverChanged: @MainActor (Bool) -> Void = { _ in }
        /// The Edit button was pressed.
        var edit: @MainActor () -> Void = {}
        var copy: @MainActor () -> Void = {}
        var delete: @MainActor () -> Void = {}
        /// The tile was clicked, anywhere but on a button. The owner opens the editor, as it does
        /// for Edit.
        var click: @MainActor () -> Void = {}
        /// What a drag carries: the promise of the file. Nil when the record is gone.
        var makePromise: @MainActor () -> NSFilePromiseProvider? = { nil }
        /// What follows the cursor in a drag: the picture of the tile at this size in points and
        /// scale factor.
        var makeDragImage: @MainActor (_ size: CGSize, _ scale: CGFloat) -> NSImage? = { _, _ in nil
        }
    }

    var handlers: Handlers
    var texts: Texts { didSet { refreshAccessibility() } }
    var style: RecentTileGeometry.Style {
        didSet {
            refreshAccessibility()
            invalidateCursor()
        }
    }
    /// A damaged tile can only be deleted: it cannot be edited, copied or dragged.
    var isDamaged: Bool {
        didSet {
            refreshAccessibility()
            invalidateCursor()
        }
    }
    /// Starts the drag session for the press that turned into a drag. Nil means the real one;
    /// tests replace it, because a real session needs the screen.
    var startDrag: ((NSEvent) -> Void)?

    private(set) var isHovering = false

    private var trackingArea: NSTrackingArea?
    private var pressStart: NSPoint?
    private var pressedTarget: RecentTileGeometry.Target?
    private var dragStarted = false
    private var buttonElements: [ButtonElement] = []

    init(style: RecentTileGeometry.Style, isDamaged: Bool, texts: Texts, handlers: Handlers) {
        self.style = style
        self.isDamaged = isDamaged
        self.texts = texts
        self.handlers = handlers
        super.init(frame: .zero)
        refreshAccessibility()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The buttons the tile shows, and so the only ones a press can hit.
    var shownButtons: RecentTileGeometry.Buttons {
        if isDamaged { return [.delete] }
        return isHovering ? [.edit, .copy, .delete] : []
    }

    /// Changes how the tile looks and tells the owner, so the buttons come and go with it.
    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        invalidateCursor()
        handlers.hoverChanged(hovering)
    }

    // MARK: Events

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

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
    }

    override func mouseExited(with event: NSEvent) {
        setHovering(false)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pressStart = point
        dragStarted = false
        pressedTarget = target(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressStart, pressedTarget == .body, !isDamaged, !dragStarted else {
            return
        }
        guard ThumbnailGeometry.isDrag(from: start, to: convert(event.locationInWindow, from: nil))
        else { return }
        dragStarted = true
        // The tile stays where it is while a copy of its picture is carried away, and looks as it
        // does at rest. No enter or exit events arrive during a drag, so the end of the drag sets
        // the look again.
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
            pressedTarget = nil
        }
        guard pressStart != nil, !dragStarted, let pressed = pressedTarget else { return }
        // Released where it was pressed, so moving off a button before letting go cancels it.
        guard target(at: convert(event.locationInWindow, from: nil)) == pressed else { return }
        switch pressed {
        case .edit: handlers.edit()
        case .copy: handlers.copy()
        case .delete: handlers.delete()
        // There is nothing to open from a damaged record.
        case .body: if !isDamaged { handlers.click() }
        }
    }

    private func target(at point: NSPoint) -> RecentTileGeometry.Target? {
        RecentTileGeometry.target(at: point, style: style, in: bounds, buttons: shownButtons)
    }

    // MARK: Cursor

    /// A tile can be dragged, so it shows the open hand; a damaged one cannot, and keeps the
    /// arrow. The buttons, when shown, are pressed, not dragged.
    override func resetCursorRects() {
        guard !isDamaged else { return }
        addCursorRect(bounds, cursor: .openHand)
        if shownButtons.contains(.edit) {
            addCursorRect(
                RecentTileGeometry.editButtonFrame(for: style, in: bounds), cursor: .arrow)
        }
        if shownButtons.contains(.copy) {
            addCursorRect(
                RecentTileGeometry.copyButtonFrame(for: style, in: bounds), cursor: .arrow)
        }
        if shownButtons.contains(.delete) {
            addCursorRect(
                RecentTileGeometry.deleteButtonFrame(for: style, in: bounds), cursor: .arrow)
        }
    }

    private func invalidateCursor() {
        window?.invalidateCursorRects(for: self)
    }

    // MARK: Tooltips

    override func layout() {
        super.layout()
        removeAllToolTips()
        if !bounds.isEmpty { addToolTip(bounds, owner: self, userData: nil) }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Where the buttons are depends on the size.
        refreshAccessibility()
    }

    /// The tooltip for what is under the cursor: a button, or else the whole tile.
    func toolTip(at point: NSPoint) -> String {
        switch target(at: point) {
        case .edit: return texts.edit
        case .copy: return texts.copy
        case .delete: return texts.deleteTooltip
        case .body, nil: return texts.tooltip
        }
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        toolTip(at: point)
    }

    // MARK: Accessibility

    /// A button of the tile for VoiceOver. VoiceOver finds the buttons without hovering, and
    /// presses them.
    private final class ButtonElement: NSAccessibilityElement {
        var press: () -> Void = {}

        override func accessibilityPerformPress() -> Bool {
            press()
            return true
        }
    }

    override func isAccessibilityElement() -> Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .group }

    override func accessibilityLabel() -> String? { texts.label }

    override func accessibilityChildren() -> [Any]? { buttonElements }

    private func refreshAccessibility() {
        func element(
            _ label: String, frame: CGRect, press: @escaping () -> Void
        ) -> ButtonElement {
            let element = ButtonElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(label)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(frame)
            element.press = press
            return element
        }
        var elements: [ButtonElement] = []
        if !isDamaged {
            elements.append(
                element(
                    texts.edit, frame: RecentTileGeometry.editButtonFrame(for: style, in: bounds)
                ) { [weak self] in self?.handlers.edit() })
            elements.append(
                element(
                    texts.copy, frame: RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
                ) { [weak self] in self?.handlers.copy() })
        }
        elements.append(
            element(
                texts.delete, frame: RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)
            ) { [weak self] in self?.handlers.delete() })
        buttonElements = elements
    }

    // MARK: Drag out

    /// What follows the cursor: the picture of the tile, shown where the picture is.
    func makeDragItem(promise: NSFilePromiseProvider) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: promise)
        let frame = RecentTileGeometry.pictureFrame(for: style, in: bounds)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        item.setDraggingFrame(
            frame,
            contents: handlers.makeDragImage(frame.size, scale) ?? NSImage(size: frame.size))
        return item
    }

    private func beginDragSession(with event: NSEvent) {
        // The record can be gone by now, if the user deleted it in the meantime.
        guard let promise = handlers.makePromise() else { return }
        beginDraggingSession(with: [makeDragItem(promise: promise)], event: event, source: self)
    }

    /// A drag out only ever copies: nothing is moved or deleted, wherever it is dropped.
    static func sourceOperationMask(for context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    /// The tile looks hovered again only if the cursor is on it: no enter or exit events arrive
    /// while a drag session runs.
    func dragEnded(cursorInside: Bool) {
        setHovering(cursorInside)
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

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        dragEnded(cursorInside: isInside(screenPoint: screenPoint))
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}

/// Puts `RecentTileEventView` on top of a tile.
struct RecentTileEvents: NSViewRepresentable {
    let style: RecentTileGeometry.Style
    let isDamaged: Bool
    let texts: RecentTileEventView.Texts
    let handlers: RecentTileEventView.Handlers

    func makeNSView(context: Context) -> RecentTileEventView {
        RecentTileEventView(style: style, isDamaged: isDamaged, texts: texts, handlers: handlers)
    }

    func updateNSView(_ view: RecentTileEventView, context: Context) {
        view.handlers = handlers
        view.texts = texts
        view.style = style
        view.isDamaged = isDamaged
    }
}
