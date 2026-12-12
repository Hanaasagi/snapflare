import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The press area (F-005, M10.3): the AppKit view that takes a press of the mouse and acts when
/// the button goes down, and the SwiftUI side that hands it what it needs. Where the areas of the
/// panel are, and what a press on each of them chooses, is `DecorationPanelPressTests`'s.
@MainActor
@Suite("PressArea")
struct PressAreaTests {
    private func mouse(_ type: NSEvent.EventType, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }

    /// The press areas that a hosting view has made, once SwiftUI has laid it out.
    static func areas(in view: NSView) -> [PressAreaView] {
        var found: [PressAreaView] = []
        if let area = view as? PressAreaView { found.append(area) }
        for subview in view.subviews { found += areas(in: subview) }
        return found
    }

    /// A view of SwiftUI in a window that is never shown, with the press area it made.
    private struct Hosted<Content: View> {
        let host: NSHostingView<Content>
        let window: NSWindow
        let area: PressAreaView
    }

    /// Hosts `content` in a window that is never shown, and waits for its press area.
    private func hosted<Content: View>(_ content: Content) throws -> Hosted<Content> {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(x: 0, y: 0, width: 80, height: 40)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        let deadline = Date().addingTimeInterval(3)
        while Self.areas(in: host).isEmpty, Date() < deadline {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return Hosted(host: host, window: window, area: try #require(Self.areas(in: host).first))
    }

    // MARK: The view

    @Test("it acts when the button goes down, once, and the rest of the press does nothing more")
    func actsAtTheMouseDown() {
        let view = PressAreaView()
        var presses = 0
        view.onPress = { presses += 1 }

        view.mouseDown(with: mouse(.leftMouseDown))
        #expect(presses == 1)
        view.mouseDragged(with: mouse(.leftMouseDragged))
        view.mouseUp(with: mouse(.leftMouseUp))
        #expect(presses == 1)
    }

    @Test("a press is a press, also when it is quick after the one before: the second of a double")
    func everyPressCounts() {
        let view = PressAreaView()
        var presses = 0
        view.onPress = { presses += 1 }

        for clicks in [1, 2, 3, 1, 1, 2] {
            view.mouseDown(with: mouse(.leftMouseDown, clicks: clicks))
            view.mouseUp(with: mouse(.leftMouseUp, clicks: clicks))
        }

        #expect(presses == 6)
    }

    @Test("a disabled area takes the press and does nothing with it")
    func disabled() {
        let view = PressAreaView()
        var presses = 0
        view.onPress = { presses += 1 }
        view.isEnabled = false

        view.mouseDown(with: mouse(.leftMouseDown))
        view.mouseUp(with: mouse(.leftMouseUp))
        #expect(presses == 0)

        view.isEnabled = true
        view.mouseDown(with: mouse(.leftMouseDown))
        #expect(presses == 1)
    }

    @Test("it takes the first click of a window that was not in front, and never moves the window")
    func firstClickAndWindow() {
        let view = PressAreaView()

        #expect(view.acceptsFirstMouse(for: nil))
        #expect(!view.mouseDownCanMoveWindow)
    }

    // MARK: The SwiftUI side

    @Test("the area that SwiftUI makes has the action, the tooltip, and is enabled")
    func madeByHosting() throws {
        var presses = 0
        let rig = try hosted(PressArea(action: { presses += 1 }, tooltip: "Indigo"))

        #expect(rig.area.isEnabled)
        #expect(rig.area.toolTip == "Indigo")
        rig.area.mouseDown(with: mouse(.leftMouseDown))
        #expect(presses == 1)
    }

    @Test("an area in what is disabled is disabled, and takes the press and lets it go nowhere")
    func disabledByTheEnvironment() throws {
        var presses = 0
        let rig = try hosted(PressArea(action: { presses += 1 }).disabled(true))

        #expect(!rig.area.isEnabled)
        rig.area.mouseDown(with: mouse(.leftMouseDown))
        #expect(presses == 0)
    }

    @Test("an area that SwiftUI updates does what the new action says, and says the new tooltip")
    func updated() throws {
        var first = 0
        var second = 0
        let rig = try hosted(PressArea(action: { first += 1 }, tooltip: "One"))

        rig.host.rootView = PressArea(action: { second += 1 }, tooltip: "Two")
        let deadline = Date().addingTimeInterval(3)
        while rig.area.toolTip != "Two", Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        rig.area.mouseDown(with: mouse(.leftMouseDown))

        #expect(rig.area.toolTip == "Two")
        #expect(first == 0 && second == 1)
    }
}
