import AppKit
import Testing

@testable import SnapFlare

/// Which desktop the Settings window opens on (F-015). `SettingsWindowSpace.apply` asks the window
/// to come to the Space the user is on and to show beside a full-screen app; the controller calls
/// it. Which Space the system really chooses is for L4; these tests keep what the window asks for.
@MainActor
@Suite("SettingsWindowSpace")
struct SettingsWindowSpaceTests {
    private func plainWindow() -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("a window is asked to come to the Space the user is on, and to show beside full-screen")
    func asksForBoth() {
        let window = plainWindow()
        SettingsWindowSpace.apply(to: window)
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    @Test("what cannot be asked for together with it is taken away, as AppKit raises for it")
    func takesAwayWhatCannotGoWith() {
        let window = plainWindow()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenPrimary]
        SettingsWindowSpace.apply(to: window)
        #expect(!window.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(!window.collectionBehavior.contains(.fullScreenPrimary))
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        window.collectionBehavior = [.fullScreenNone]
        SettingsWindowSpace.apply(to: window)
        #expect(!window.collectionBehavior.contains(.fullScreenNone))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    @Test("the rest of what the framework set up is left as it was")
    func keepsTheRest() {
        let window = plainWindow()
        let others: NSWindow.CollectionBehavior = [
            .managed, .participatesInCycle, .fullScreenDisallowsTiling,
        ]
        window.collectionBehavior = others
        SettingsWindowSpace.apply(to: window)
        #expect(window.collectionBehavior.isSuperset(of: others))
    }

    @Test("asking twice is the same as asking once")
    func askingTwice() {
        let window = plainWindow()
        SettingsWindowSpace.apply(to: window)
        let once = window.collectionBehavior
        SettingsWindowSpace.apply(to: window)
        #expect(window.collectionBehavior == once)
    }
}
