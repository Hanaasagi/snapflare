import AppKit
import SwiftUI

/// The AppKit side of the control bar of a scrolling capture: the content of its panel (F-101).
///
/// It hosts `ScrollBarView`, which only draws, and takes everything the mouse does: which button
/// the cursor is on, a press and the release that completes it, and the tooltips. A panel that
/// never becomes key is not a place for SwiftUI's own hover and buttons, so every event goes to
/// this view and none to the hosted one. The parts are where `ScrollBarGeometry` says they are,
/// and this view has the same top-left origin, so the clicks and the picture agree.
@MainActor
final class ScrollBarEventView: NSView, NSViewToolTipOwner {
    /// A button was pressed, and released on the same button. Buttons that are not enabled in
    /// the phase of the capture are never reported.
    var onPress: (ScrollBarGeometry.Button) -> Void = { _ in }
    /// The language of the tooltips: the one of the app.
    var locale = Locale.current

    private(set) var display: ScrollDisplay
    /// The enabled button the cursor is on.
    private(set) var hovered: ScrollBarGeometry.Button?
    /// The enabled button the mouse went down on, until it is up.
    private(set) var pressed: ScrollBarGeometry.Button?

    private let hostingView: NSHostingView<LanguageRoot<ScrollBarView>>
    private var trackingArea: NSTrackingArea?

    init(display: ScrollDisplay) {
        self.display = display
        hostingView = NSHostingView(rootView: LanguageRoot { ScrollBarView(display: display) })
        super.init(frame: NSRect(origin: .zero, size: ScrollBarGeometry.size))
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The origin is at the top left, like the geometry of the bar and the picture of it.
    override var isFlipped: Bool { true }

    /// Changes what the bar says. A button that is not enabled any more loses the cursor and the
    /// press.
    func show(_ display: ScrollDisplay) {
        guard display != self.display else { return }
        self.display = display
        if let hovered, !hovered.isEnabled(in: display.phase) { self.hovered = nil }
        if let pressed, !pressed.isEnabled(in: display.phase) { self.pressed = nil }
        refresh()
    }

    /// What the bar is drawn with: the button the cursor is on, and the button that is held down,
    /// which looks pressed only while the cursor is on it.
    var drawn: (hovered: ScrollBarGeometry.Button?, pressed: ScrollBarGeometry.Button?) {
        (hovered, pressed == hovered ? pressed : nil)
    }

    private func refresh() {
        hostingView.rootView = LanguageRoot {
            ScrollBarView(
                display: display, hovered: drawn.hovered, pressed: drawn.pressed,
                onPress: { [weak self] in self?.activate($0) })
        }
    }

    /// What a button does: the release of the mouse on it, and an accessibility action on the
    /// hosted button, which VoiceOver triggers without the mouse.
    func activate(_ button: ScrollBarGeometry.Button) {
        guard button.isEnabled(in: display.phase) else { return }
        onPress(button)
    }

    // MARK: Events

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    /// The hosted view only draws, so every point inside the bar is this view's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    /// The enabled button under `event`, if there is one.
    private func button(under event: NSEvent) -> ScrollBarGeometry.Button? {
        let point = convert(event.locationInWindow, from: nil)
        return ScrollBarGeometry.button(at: point).flatMap {
            $0.isEnabled(in: display.phase) ? $0 : nil
        }
    }

    private func setHovered(_ button: ScrollBarGeometry.Button?) {
        guard button != hovered else { return }
        hovered = button
        refresh()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(button(under: event))
    }

    override func mouseMoved(with event: NSEvent) {
        setHovered(button(under: event))
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(nil)
    }

    override func mouseDown(with event: NSEvent) {
        let button = button(under: event)
        pressed = button
        hovered = button
        refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        setHovered(button(under: event))
    }

    override func mouseUp(with event: NSEvent) {
        let started = pressed
        let released = button(under: event)
        pressed = nil
        hovered = released
        refresh()
        // A button counts when the release is on it as well: moving off it cancels the press.
        if let started, started == released { activate(started) }
    }

    // MARK: Tooltips

    override func layout() {
        super.layout()
        removeAllToolTips()
        if !bounds.isEmpty { addToolTip(bounds, owner: self, userData: nil) }
    }

    /// The tooltip for what is under the cursor: each button says what it does; the rest of the
    /// bar says nothing.
    func toolTip(at point: NSPoint) -> String {
        ScrollBarGeometry.button(at: point).map { ScrollText.help(for: $0, locale: locale) } ?? ""
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        toolTip(at: point)
    }
}
