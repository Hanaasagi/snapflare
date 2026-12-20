import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

@Suite("GuideHoverView")
@MainActor
struct GuideHoverViewTests {
    private func event(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    private func makeView() -> GuideHoverView {
        GuideHoverView(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
    }

    @Test("it tells its owner when the pointer comes in, and when it goes out")
    func comesAndGoes() {
        let view = makeView()
        var changes: [Bool] = []
        view.onChange = { changes.append($0) }
        #expect(!view.isHovering)
        view.mouseEntered(with: event(.mouseEntered))
        #expect(view.isHovering)
        view.mouseExited(with: event(.mouseExited))
        #expect(!view.isHovering)
        #expect(changes == [true, false])
    }

    @Test("it says a thing once: an entry after an entry, or an exit after an exit, is nothing")
    func saysItOnce() {
        let view = makeView()
        var changes: [Bool] = []
        view.onChange = { changes.append($0) }
        view.mouseExited(with: event(.mouseExited))
        view.mouseEntered(with: event(.mouseEntered))
        view.mouseEntered(with: event(.mouseEntered))
        view.mouseExited(with: event(.mouseExited))
        view.mouseExited(with: event(.mouseExited))
        #expect(changes == [true, false])
    }

    @Test("its area is active whatever the app is doing: the card is never in front")
    func areaIsAlwaysActive() throws {
        let view = makeView()
        view.updateTrackingAreas()
        #expect(view.trackingAreas.count == 1)
        let area = try #require(view.trackingAreas.first)
        // An area that is active in the key window or in the active app never fires over the
        // card: its window is not the key one, and the app is not the one in front.
        #expect(area.options.contains(.activeAlways))
        #expect(area.options.contains(.mouseEnteredAndExited))
        #expect(area.options.contains(.inVisibleRect))
        // The pointer cannot be changed from here (ADR-023), so no cursor is asked for.
        #expect(!area.options.contains(.cursorUpdate))
    }

    @Test("making the area again leaves one area, not two")
    func oneArea() {
        let view = makeView()
        view.updateTrackingAreas()
        view.updateTrackingAreas()
        #expect(view.trackingAreas.count == 1)
    }

    @Test("it takes no click: what is under it gets it")
    func takesNoClick() {
        let view = makeView()
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 40))
        holder.addSubview(view)
        #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil)
        #expect(holder.hitTest(NSPoint(x: 10, y: 10)) !== view)
    }

    @Test("a view that goes out of its window with the pointer in it says the pointer is out")
    func leavesWithTheWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 40), styleMask: [.borderless],
            backing: .buffered, defer: true)
        let view = makeView()
        window.contentView?.addSubview(view)
        var changes: [Bool] = []
        view.onChange = { changes.append($0) }
        view.mouseEntered(with: event(.mouseEntered))
        view.removeFromSuperview()
        #expect(changes == [true, false])
        #expect(!view.isHovering)
    }

    @Test("the SwiftUI side hands its closure to the view, and a new one replaces it")
    func representable() {
        var first: [Bool] = []
        var second: [Bool] = []
        let tracker = GuideHoverTracker { first.append($0) }
        let view = tracker.makeHoverView()
        view.mouseEntered(with: event(.mouseEntered))
        #expect(first == [true])
        GuideHoverTracker { second.append($0) }.update(view)
        view.mouseExited(with: event(.mouseExited))
        #expect(first == [true])
        #expect(second == [false])
    }
}
