import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The settings of the notice's window and the size of what it shows (F-015). That the window
/// takes nothing from the user is what these settings are for: the app is not activated by it,
/// the window is neither key nor main, and the mouse goes through it. How it looks is for the
/// Previews (L3), and what happens to the front app when it comes is for L4.
@MainActor
@Suite("LaunchNoticePanel")
struct LaunchNoticePanelTests {
    @Test("it takes neither the keyboard nor the front place nor a click")
    func takesNothing() {
        let panel = LaunchNoticePanel()

        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.hidesOnDeactivate)
    }

    @Test("it floats over the windows of other apps, on every space and over full-screen apps")
    func floatsEverywhere() {
        let panel = LaunchNoticePanel()

        #expect(panel.isFloatingPanel)
        #expect(panel.level == .floating)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(panel.collectionBehavior.contains(.ignoresCycle))
        #expect(panel.collectionBehavior.contains(.stationary))
    }

    @Test("the window is transparent, so that the sheet is what is seen, and it has a shadow")
    func transparentWithAShadow() {
        let panel = LaunchNoticePanel()

        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.hasShadow)
    }

    @Test("it is as large as its line asks, and a longer line is a wider notice")
    func sizeFollowsTheLine() {
        let panel = LaunchNoticePanel()

        let short = panel.size(saying: "SnapFlare is running")
        let long = panel.size(saying: "SnapFlare is running, and has been for a good while now")

        #expect(short.width > LaunchNoticeView.logoSide)
        #expect(short.height >= LaunchNoticeView.logoSide)
        #expect(long.width > short.width)
        #expect(long.height == short.height)
    }

    @Test("a line that is too long is cut short, and the notice stays within a screen")
    func longLineIsCut() {
        let panel = LaunchNoticePanel()
        let line = String(repeating: "SnapFlare is running. ", count: 30)

        let size = panel.size(saying: line)

        #expect(size.width < 600)
    }

    @Test("it is put where it is told, with the alpha it is given")
    func orderedIn() {
        let panel = LaunchNoticePanel()
        let frame = CGRect(x: 100, y: 200, width: 260, height: 72)

        panel.orderIn(saying: "SnapFlare is running", at: frame, alpha: 0)
        defer { panel.orderOut() }

        #expect(panel.frame == frame)
        #expect(panel.alphaValue == 0)
        #expect(panel.contentView is NSHostingView<LaunchNoticeView>)
    }

    @Test("a hint under the line makes the notice as wide as the longer of the two")
    func sizeWithAHint() {
        let panel = LaunchNoticePanel()

        let plain = panel.size(saying: "SnapFlare is running")
        let withHint = panel.size(
            saying: "SnapFlare is running",
            hint: "A hint that is a good deal longer than the line above it")

        #expect(withHint.width > plain.width)
        #expect(withHint.height >= LaunchNoticeView.logoSide)
        #expect(withHint.height < 120)
    }

    @Test("it shows the hint it is given, and a different hint is a different view")
    func hintIsShown() {
        let panel = LaunchNoticePanel()
        let frame = CGRect(x: 0, y: 0, width: 260, height: 72)
        defer { panel.orderOut() }

        panel.orderIn(saying: "One", hint: "Two", at: frame, alpha: 0)
        let first = panel.contentView as? NSHostingView<LaunchNoticeView>
        #expect(first?.rootView.hint == "Two")

        panel.orderIn(saying: "One", hint: "Three", at: frame, alpha: 0)
        let second = panel.contentView as? NSHostingView<LaunchNoticeView>
        #expect(second?.rootView.hint == "Three")
    }

    @Test("when it goes it lets go of what it showed")
    func letsGo() {
        let panel = LaunchNoticePanel()
        // Fully transparent: the window is ordered in, and nothing of it shows on the screen of
        // whoever runs the tests.
        panel.orderIn(
            saying: "SnapFlare is running", at: CGRect(x: 0, y: 0, width: 260, height: 72),
            alpha: 0)

        panel.orderOut()

        #expect(panel.contentView == nil)
        #expect(!panel.isVisible)
    }
}
