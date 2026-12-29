import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The Settings window the app owns (F-009, M11.10 v2; ADR-059 revision 2). It is configured once:
/// fixed size, hidden transparent title bar, no separator, no minimize or zoom, the active Space.
/// Nothing here shows the window to the user.
@MainActor
@Suite("Settings window controller")
struct SettingsWindowControllerTests {
    private func makeController(onClose: @escaping () -> Void = {}) -> SettingsWindowController {
        SettingsWindowController(content: { _ in NSView() }, onClose: onClose)
    }

    @Test("the window is fixed at 660 by 420, full-size content, blank visible title, no separator")
    func windowConfiguration() throws {
        let controller = makeController()
        let window = try #require(controller.window)
        #expect(window.contentMinSize == NSSize(width: 660, height: 420))
        #expect(window.contentMaxSize == NSSize(width: 660, height: 420))
        #expect(window.styleMask.contains(.fullSizeContentView))
        // A visible but blank title reserves the toolbar's title region so the language picker
        // (.primaryAction) right-aligns; the page name is drawn in the content.
        #expect(window.titleVisibility == .visible)
        #expect(window.title == " ")
        #expect(window.titlebarAppearsTransparent)
        #expect(window.titlebarSeparatorStyle == .none)
        #expect(window.standardWindowButton(.miniaturizeButton)?.isEnabled == false)
        #expect(window.standardWindowButton(.zoomButton)?.isEnabled == false)
    }

    @Test("the window asks for the Space the user is on, and to show beside full-screen")
    func space() throws {
        let controller = makeController()
        let window = try #require(controller.window)
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    @Test("showing asks for the active Space again, in case it was changed")
    func showAsksForSpace() throws {
        let controller = makeController()
        let window = try #require(controller.window)
        window.collectionBehavior = [.managed, .fullScreenNone]
        controller.show()
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(!window.collectionBehavior.contains(.fullScreenNone))
        window.orderOut(nil)
    }

    @Test("closing tells the owner, so the launcher gives the keyboard back")
    func closingTellsTheOwner() throws {
        var closes = 0
        let controller = makeController { closes += 1 }
        let window = try #require(controller.window)
        window.close()
        #expect(closes == 1)
    }

    @Test("the page change keeps the accessibility title in step (the displayed title stays blank)")
    func titleFollowsThePage() throws {
        var report: ((SettingsPage) -> Void)?
        let controller = SettingsWindowController(
            content: { pageChanged in
                report = pageChanged
                return NSView()
            }, onClose: {})
        let window = try #require(controller.window)
        report?(.about)
        #expect(window.title == " ")
        let about = RecentsText.string(
            "settings.tab.about", locale: LanguageStore.shared.snapshot.uiLocale)
        #expect(window.accessibilityTitle() == about)
    }
}
