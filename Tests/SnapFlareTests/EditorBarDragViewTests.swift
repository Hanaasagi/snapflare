import AppKit
import Testing

@testable import SnapFlare

/// A window that writes down what it is asked to do with a press on the bar.
@MainActor
private final class SpyWindow: NSWindow {
    var calls: [String] = []

    override func performZoom(_ sender: Any?) { calls.append("zoom") }
    override func performMiniaturize(_ sender: Any?) { calls.append("minimize") }
    override func performDrag(with event: NSEvent) { calls.append("drag") }
}

/// What a press on the part of the bar that has no button does (M10.4): the window is moved, and
/// a double click does what the user chose for the title bar, as far as the window can: it cannot
/// be zoomed.
@MainActor
@Suite("EditorBarDragView")
struct EditorBarDragViewTests {
    private func make(
        _ action: TitleBarDoubleClick = .nothing
    ) -> (view: EditorBarDragView, window: SpyWindow) {
        _ = NSApplication.shared
        let window = SpyWindow(
            contentRect: CGRect(x: 0, y: 0, width: 400, height: 200), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = EditorBarDragView(frame: CGRect(x: 0, y: 100, width: 400, height: 52))
        view.doubleClickAction = { action }
        window.contentView?.addSubview(view)
        return (view, window)
    }

    private func press(_ window: NSWindow, clickCount: Int) throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: CGPoint(x: 40, y: 120), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                clickCount: clickCount, pressure: 1))
    }

    @Test("the setting of the system for a double click on the title bar: only minimize is done")
    func settings() {
        #expect(TitleBarDoubleClick(setting: "Minimize") == .minimize)
        #expect(TitleBarDoubleClick(setting: "None") == .nothing)
    }

    @Test("maximize is not done, since the window cannot be zoomed: it is nothing, like no setting")
    func zoomSettingIsNothing() {
        #expect(TitleBarDoubleClick(setting: "Maximize") == .nothing)
        #expect(TitleBarDoubleClick(setting: nil) == .nothing)
        #expect(TitleBarDoubleClick(setting: "") == .nothing)
        #expect(TitleBarDoubleClick(setting: "Fill") == .nothing)
        #expect(TitleBarDoubleClick(setting: "minimize") == .nothing)
    }

    @Test("a press on the bar takes hold of the window to move it")
    func press() throws {
        let (view, window) = make()
        view.mouseDown(with: try press(window, clickCount: 1))
        #expect(window.calls == ["drag"])
    }

    @Test(
        "a double click does not zoom the window, as the title bar of a window that cannot be does not"
    )
    func doubleClickDoesNotZoom() throws {
        // What the system setting `Maximize` comes to.
        let (view, window) = make(TitleBarDoubleClick(setting: "Maximize"))
        view.mouseDown(with: try press(window, clickCount: 2))
        #expect(window.calls.isEmpty)
    }

    @Test("a double click minimizes the window when the user chose that")
    func doubleClickMinimizes() throws {
        let (view, window) = make(.minimize)
        view.mouseDown(with: try press(window, clickCount: 2))
        #expect(window.calls == ["minimize"])
    }

    @Test("a double click does nothing when the user chose that, and does not move the window")
    func doubleClickDoesNothing() throws {
        let (view, window) = make(.nothing)
        view.mouseDown(with: try press(window, clickCount: 2))
        #expect(window.calls.isEmpty)
    }

    @Test("a third click is a press like the first, and does not do the double click over again")
    func thirdClick() throws {
        let (view, window) = make(.minimize)
        view.mouseDown(with: try press(window, clickCount: 3))
        #expect(window.calls == ["drag"])
    }

    @Test("a view that is in no window has nothing to move")
    func noWindow() throws {
        let view = EditorBarDragView(frame: CGRect(x: 0, y: 0, width: 100, height: 52))
        let event = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        view.mouseDown(with: event)
    }

    @Test("the window is moved by the press itself, not by the system's mouse-down rule")
    func ownDrag() {
        let (view, _) = make()
        #expect(!view.mouseDownCanMoveWindow)
    }

    @Test("a click that brings the window forward is a click on the bar as well")
    func firstMouse() {
        let (view, _) = make()
        #expect(view.acceptsFirstMouse(for: nil))
    }
}
