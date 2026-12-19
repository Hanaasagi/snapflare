import AppKit
import SwiftUI

/// The icon that the user drags from the card of the permission guide into the list in System
/// Settings (F-017).
///
/// What it carries is the app as a file URL, and nothing else: that is the one type of the
/// pasteboard that the probe found the list takes (it took the icon, did not ask for a password,
/// and switched the app on), and a drag with only the older file-name type could not even be
/// started. Types the list did not need are not written.
///
/// The card is a panel that never takes the focus and System Settings is the app in front, so
/// the first click on the icon has to start the drag, not only activate a window.
final class GuideDragIconView: NSView, NSDraggingSource {
    /// How far the pointer has to move after the button went down for it to be a drag, in points.
    static let dragThreshold: CGFloat = 4
    /// The side of the picture that follows the pointer, in points.
    static let dragImageSide: CGFloat = 56

    /// The pasteboard item of a drag of `app`: its file URL, as `public.file-url`, only.
    static func pasteboardItem(for app: URL) -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(app.absoluteString, forType: .fileURL)
        return item
    }

    /// What the list in System Settings may do with the icon: copy it, and nothing else. The app
    /// is not moved and not linked, it stays where it is.
    static func operation(for context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    /// Whether moving the pointer from `start` to `current` is enough to start a drag.
    static func isDrag(from start: CGPoint, to current: CGPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) >= dragThreshold
    }

    var appURL: URL
    var icon: NSImage
    /// Called when the drag begins, and when it ends, whether or not the list took the icon.
    var onDragBegan: () -> Void = {}
    var onDragEnded: () -> Void = {}

    private var mouseDownPoint: NSPoint?

    init(appURL: URL, icon: NSImage, label: String) {
        self.appURL = appURL
        self.icon = icon
        super.init(frame: NSRect(x: 0, y: 0, width: Self.dragImageSide, height: Self.dragImageSide))
        setAccessibilityLabel(label)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.dragImageSide, height: Self.dragImageSide)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        icon.draw(in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint, Self.isDrag(from: start, to: event.locationInWindow)
        else { return }
        mouseDownPoint = nil
        beginDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
    }

    private func beginDrag(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: Self.pasteboardItem(for: appURL))
        let side = Self.dragImageSide
        let pointer = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(
            NSRect(x: pointer.x - side / 2, y: pointer.y - side / 2, width: side, height: side),
            contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
        onDragBegan()
    }

    // MARK: NSDraggingSource

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        Self.operation(for: context)
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        onDragEnded()
    }
}

/// `GuideDragIconView` in a SwiftUI card.
struct GuideDragIcon: NSViewRepresentable {
    let appURL: URL
    let icon: NSImage
    let label: String
    var onDragBegan: () -> Void = {}
    var onDragEnded: () -> Void = {}

    func makeNSView(context: Context) -> GuideDragIconView {
        let view = GuideDragIconView(appURL: appURL, icon: icon, label: label)
        update(view)
        return view
    }

    func updateNSView(_ view: GuideDragIconView, context: Context) {
        update(view)
    }

    private func update(_ view: GuideDragIconView) {
        view.appURL = appURL
        view.icon = icon
        view.setAccessibilityLabel(label)
        view.onDragBegan = onDragBegan
        view.onDragEnded = onDragEnded
    }
}
