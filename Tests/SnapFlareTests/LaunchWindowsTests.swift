import AppKit
import Testing

@testable import SnapFlare

/// The windows that SwiftUI opens by itself at launch are taken away (F-015). Only the window of
/// the `Settings` scene is meant: the panels of the drawer and the notice are not.
@MainActor
@Suite("LaunchWindows")
struct LaunchWindowsTests {
    @MainActor
    private final class FakeWindow: LaunchWindow {
        let name: String
        var isVisible: Bool
        var isTitledWindow: Bool
        var isPanelWindow: Bool
        private(set) var orderedOut = false

        init(
            _ name: String, isVisible: Bool = true, isTitledWindow: Bool = true,
            isPanelWindow: Bool = false
        ) {
            self.name = name
            self.isVisible = isVisible
            self.isTitledWindow = isTitledWindow
            self.isPanelWindow = isPanelWindow
        }

        func takeOffScreen() {
            orderedOut = true
            isVisible = false
        }
    }

    @Test("a window with a title bar that is on screen is ordered out")
    func hidesTheSettingsWindow() {
        let settings = FakeWindow("Settings")

        let count = LaunchWindows.hideOpenedByTheFramework([settings])

        #expect(settings.orderedOut)
        #expect(count == 1)
    }

    @Test("a window that is not on screen is left alone")
    func leavesHiddenWindows() {
        let hidden = FakeWindow("hidden", isVisible: false)

        let count = LaunchWindows.hideOpenedByTheFramework([hidden])

        #expect(!hidden.orderedOut)
        #expect(count == 0)
    }

    @Test("a window without a title bar is left alone")
    func leavesBorderlessWindows() {
        let borderless = FakeWindow("overlay", isTitledWindow: false)

        let count = LaunchWindows.hideOpenedByTheFramework([borderless])

        #expect(!borderless.orderedOut)
        #expect(count == 0)
    }

    @Test("a panel is left alone, a titled one too")
    func leavesPanels() {
        let panel = FakeWindow("panel", isPanelWindow: true)

        let count = LaunchWindows.hideOpenedByTheFramework([panel])

        #expect(!panel.orderedOut)
        #expect(count == 0)
    }

    @Test("only the ones that qualify are ordered out, and they are counted")
    func mixed() {
        let settings = FakeWindow("Settings")
        let panel = FakeWindow("panel", isTitledWindow: false, isPanelWindow: true)
        let hidden = FakeWindow("hidden", isVisible: false)

        let count = LaunchWindows.hideOpenedByTheFramework([panel, settings, hidden])

        #expect(count == 1)
        #expect(settings.orderedOut)
        #expect(!panel.orderedOut)
        #expect(!hidden.orderedOut)
    }

    @Test("with no windows there is nothing to do")
    func noWindows() {
        #expect(LaunchWindows.hideOpenedByTheFramework([]) == 0)
    }

    /// Counts the closes of a window, for a test that has to tell ordering out from closing.
    private final class CloseCounter: @unchecked Sendable {
        var closes = 0
    }

    @Test("a real window is ordered out and not closed, so that Settings can bring it back")
    func realWindowIsNotClosed() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let counter = CloseCounter()
        let token = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: nil
        ) { _ in counter.closes += 1 }
        defer { NotificationCenter.default.removeObserver(token) }

        window.takeOffScreen()

        #expect(counter.closes == 0)
        #expect(!window.isVisible)
    }

    @Test("a real window answers the same way")
    func realWindows() {
        let titled = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
            backing: .buffered, defer: true)
        titled.isReleasedWhenClosed = false
        let borderless = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.borderless],
            backing: .buffered, defer: true)
        borderless.isReleasedWhenClosed = false
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled, .utilityWindow], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false

        #expect(titled.isTitledWindow)
        #expect(!titled.isPanelWindow)
        #expect(!borderless.isTitledWindow)
        #expect(panel.isTitledWindow)
        #expect(panel.isPanelWindow)
    }
}
