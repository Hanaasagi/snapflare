import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// Which desktop the Settings window opens on (F-015). A window that is shown again goes back to
/// the Space it was last shown on, and the system takes the user there; the window has to ask to
/// come to the Space the user is on instead, and to be shown beside a full-screen app. Which Space
/// the system really chooses is for L4; what these tests keep is what the window asks for.
///
/// The real Settings view is put in a real window that is never shown: the framework makes the
/// window of the `Settings` scene, so the only way to reach it is from a view in it.
@MainActor
@Suite("SettingsWindowSpace")
struct SettingsWindowSpaceTests {
    @MainActor
    private final class Counter {
        var closes = 0
    }

    /// The real Settings view in a window that is never shown. The window has not been put on
    /// screen, so nothing was shown to the user.
    private func settingsWindow(counting counter: Counter = Counter()) -> NSWindow {
        _ = NSApplication.shared
        let view = SettingsView(
            permission: PermissionState(permission: .fixed(.granted)), shortcuts: .preview(),
            general: .preview(), about: AboutInfo(infoDictionary: nil),
            onClose: { counter.closes += 1 })
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        return window
    }

    /// A window that is not made by the Settings view, to set up as the test needs.
    private func plainWindow() -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    /// Whether the observer that the Settings view puts behind its content has reached `window`.
    private func hasObserver(_ window: NSWindow) -> Bool {
        func contains(_ view: NSView) -> Bool {
            view is SettingsWindowObserver.ObserverView || view.subviews.contains(where: contains)
        }
        return window.contentView.map(contains) ?? false
    }

    /// Runs the run loop until `done` holds, for at most three seconds.
    private func spin(until done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while !done(), Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return done()
    }

    // MARK: - The window of the real Settings view

    @Test("the observer in the real Settings view reaches the window it is in")
    func observerIsInTheWindow() {
        let window = settingsWindow()

        #expect(spin { hasObserver(window) })
    }

    @Test("the window of the real Settings view asks for the Space the user is on")
    func asksForTheActiveSpace() {
        let window = settingsWindow()
        #expect(spin { hasObserver(window) })

        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    @Test("the window asks again when it becomes key, in case the framework set it up again")
    func asksAgainWhenItBecomesKey() {
        let window = settingsWindow()
        #expect(spin { hasObserver(window) })
        window.collectionBehavior = [.managed, .fullScreenNone]

        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)

        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(!window.collectionBehavior.contains(.fullScreenNone))
    }

    @Test("a window that was made to ask is not asked again once it has gone from the view")
    func stopsAskingWhenTheViewGoesAway() {
        let window = settingsWindow()
        #expect(spin { hasObserver(window) })

        window.contentView = NSView()
        window.collectionBehavior = [.managed]
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)

        #expect(window.collectionBehavior == [.managed])
    }

    @Test("the owner is told each time the window closes, as the framework keeps the window")
    func closingTellsTheOwner() {
        let counter = Counter()
        let window = settingsWindow(counting: counter)
        #expect(spin { hasObserver(window) })

        window.close()
        #expect(counter.closes == 1)

        // A window that is not on screen posts nothing when it is closed again, so what the
        // framework posts when it shows the kept window and closes it again is posted here.
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
        #expect(counter.closes == 2)
    }

    // MARK: - What is asked for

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
