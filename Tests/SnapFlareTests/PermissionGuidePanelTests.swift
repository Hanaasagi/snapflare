import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

@Suite("PermissionGuidePanel")
@MainActor
struct PermissionGuidePanelTests {
    private func makeState() -> PermissionGuideCardState {
        PermissionGuideCardState(
            step: .turnOn,
            card: PermissionGuideText.card(
                for: .turnOn, version: PermissionGuideVersion(majorVersion: 26, minorVersion: 6),
                locale: Locale(identifier: "en")),
            appURL: URL(fileURLWithPath: "/Applications/SnapFlare.app"), icon: NSImage())
    }

    private func makePanel(_ state: PermissionGuideCardState? = nil) -> PermissionGuidePanel {
        PermissionGuidePanel(state: state ?? makeState(), actions: PermissionGuideActions())
    }

    @Test("the card never takes the focus: it is never key or main")
    func neverKeyOrMain() {
        let panel = makePanel()
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
    }

    @Test("the card does not activate the app")
    func nonactivating() {
        let panel = makePanel()
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.styleMask.contains(.borderless))
        #expect(!panel.hidesOnDeactivate)
    }

    @Test("the card is at the ordinary window level, where the window of System Settings is")
    func ordinaryLevel() {
        let panel = makePanel()
        #expect(panel.level == .normal)
        #expect(!panel.isFloatingPanel)
    }

    @Test("the card is a transparent window with a shadow, on one space only")
    func appearance() {
        let panel = makePanel()
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.hasShadow)
        #expect(panel.collectionBehavior == [.ignoresCycle])
        #expect(!panel.isReleasedWhenClosed)
    }

    @Test("the pointer goes through the card while an icon is dragged, and not after")
    func mouseThrough() {
        let panel = makePanel()
        #expect(!panel.ignoresMouseEvents)
        panel.setMouseThrough(true)
        #expect(panel.ignoresMouseEvents)
        panel.setMouseThrough(false)
        #expect(!panel.ignoresMouseEvents)
    }

    @Test("the first click on the card acts, and the card cannot be dragged away")
    func firstClick() throws {
        let panel = makePanel()
        let hosting = try #require(panel.contentView)
        #expect(hosting.acceptsFirstMouse(for: nil))
        #expect(!hosting.mouseDownCanMoveWindow)
        #expect(!panel.isMovableByWindowBackground)
    }

    @Test("the card is not on screen before it is shown")
    func notShownYet() {
        let panel = makePanel()
        #expect(!panel.isVisible)
    }

    // MARK: Ordering, with windows that stand in for System Settings (L2)

    /// A window that cannot be seen and cannot be clicked, far away from every display. It is what
    /// the window of System Settings is to the card, for the test of the order: the window server
    /// knows both, and says which is in front.
    private func standIn() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 200, height: 200),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .normal
        return window
    }

    /// Lets the run loop turn until `condition` holds, for five seconds at most. The window
    /// server learns of a window that was ordered in on a turn of the loop, not at once.
    private func spinUntil(_ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: 5)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        return condition()
    }

    @Test(
        "the card is put in front of the window of System Settings, and put back when it is raised")
    func orderingInFront() {
        let settings = standIn()
        settings.orderFrontRegardless()
        defer { settings.orderOut(nil) }
        let panel = makePanel()
        panel.present(
            at: CGRect(x: -29_000, y: -29_000, width: 426, height: 128),
            above: settings.windowNumber)
        defer { panel.hide() }
        #expect(spinUntil { panel.isAbove(windowNumber: settings.windowNumber) })

        // System Settings is raised over the card.
        settings.order(.above, relativeTo: panel.windowNumber)
        #expect(spinUntil { !panel.isAbove(windowNumber: settings.windowNumber) })

        // The card is put back.
        panel.orderAbove(windowNumber: settings.windowNumber)
        #expect(spinUntil { panel.isAbove(windowNumber: settings.windowNumber) })
    }

    @Test("the card goes where it is told, and away when it is hidden")
    func movesAndHides() {
        let settings = standIn()
        settings.orderFrontRegardless()
        defer { settings.orderOut(nil) }
        let panel = makePanel()
        let first = CGRect(x: -29_000, y: -29_000, width: 426, height: 128)
        panel.present(at: first, above: settings.windowNumber)
        #expect(panel.isVisible)
        #expect(panel.frame == first)
        let second = CGRect(x: -28_900, y: -28_950, width: 420, height: 134)
        panel.move(to: second)
        #expect(panel.frame == second)
        panel.hide()
        #expect(!panel.isVisible)
    }
}
