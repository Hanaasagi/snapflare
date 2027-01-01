import AppKit
import Testing

@testable import SnapFlare

/// The hover wiring of a control (M12.5): resting on it asks for a tip with its name and screen
/// rect, leaving takes it down, no name means no tip. A stub presenter stands in for the window, so
/// no window is made (a window would make the test process a foreground app). The real tip's look
/// and timing, and that a real pointer triggers the hover, are for L4.
@MainActor
@Suite("HoverTip")
struct HoverTipTests {
    private final class StubPresenter: ToolTipPresenting {
        var shown: [(text: String, anchor: NSRect)] = []
        var hides = 0
        func show(text: String, anchor: NSRect) { shown.append((text, anchor)) }
        func hide() { hides += 1 }
    }

    private let anchor = NSRect(x: 100, y: 200, width: 28, height: 24)

    @Test("resting on a named control asks for the tip at its screen rect")
    func enter() {
        let stub = StubPresenter()
        HoverTip.act(hovering: true, text: "Arrow", anchor: anchor, presenter: stub)
        #expect(stub.shown.count == 1)
        #expect(stub.shown.first?.text == "Arrow")
        #expect(stub.shown.first?.anchor == anchor)
        #expect(stub.hides == 0)
    }

    @Test("leaving takes the tip down")
    func exit() {
        let stub = StubPresenter()
        HoverTip.act(hovering: false, text: "Arrow", anchor: anchor, presenter: stub)
        #expect(stub.hides == 1)
        #expect(stub.shown.isEmpty)
    }

    @Test("no name means no tip")
    func nilText() {
        let stub = StubPresenter()
        HoverTip.act(hovering: true, text: nil, anchor: anchor, presenter: stub)
        #expect(stub.shown.isEmpty)
    }

    @Test("an empty name means no tip")
    func emptyText() {
        let stub = StubPresenter()
        HoverTip.act(hovering: true, text: "", anchor: anchor, presenter: stub)
        #expect(stub.shown.isEmpty)
    }
}
