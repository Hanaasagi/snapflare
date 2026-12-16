import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The made-up screens of the previews of the editing in place, built without a preview canvas, so
/// that a change that breaks one is a failure of a test and not of a canvas that nobody opened.
@MainActor
@Suite("QuickEditOverlayPreview")
struct QuickEditOverlayPreviewTests {
    private let windowSize = CGSize(width: 360, height: 230)

    private func picture(in container: NSView) throws -> SelectionPictureView {
        try #require(container.subviews.compactMap { $0 as? SelectionPictureView }.first)
    }

    private func layer(in container: NSView) throws -> QuickEditLayerView {
        try #require(container.subviews.compactMap { $0 as? QuickEditLayerView }.first)
    }

    @Test(
        "a window is shown over the picture of the desktop, where it is put, light and dark",
        arguments: [false, true])
    func windowVariant(dark: Bool) throws {
        let shown = CGRect(x: 40, y: 76, width: 360, height: 230)
        let preview = QuickEditOverlayPreview(
            dark: dark, region: CGRect(origin: .zero, size: windowSize), windowFrame: shown)

        let container = preview.makeView()

        let height = QuickEditOverlayPreview.size.height
        #expect(
            try picture(in: container).insetFrame == QuickEditGeometry.flipped(shown, in: height))
        // The picture is the window's: its selection is counted in the points of the window.
        #expect(
            try picture(in: container).labelText == "360 × 230")
        _ = try layer(in: container)
    }

    @Test("a window that is shown smaller says the size that it has")
    func smallerWindowVariant() throws {
        let preview = QuickEditOverlayPreview(
            dark: false, region: CGRect(x: 0, y: 0, width: 720, height: 440),
            windowFrame: CGRect(x: 120, y: 30, width: 400, height: 244.4),
            windowSize: CGSize(width: 720, height: 440))

        let container = preview.makeView()

        #expect(try picture(in: container).labelText == "720 × 440")
    }

    @Test("a preview with Increase Contrast has the marks in the look that it gives, and no other")
    func increasedContrastVariant() throws {
        let usual = QuickEditOverlayPreview(dark: false).makeView()
        let stronger = QuickEditOverlayPreview(dark: false, increasesContrast: true).makeView()

        #expect(try layer(in: usual).chromeStyle == nil)
        #expect(try layer(in: stronger).chromeStyle?.increasesContrast == true)
    }

    @Test("the picture of the desktop has no window over it")
    func desktopVariant() throws {
        let container = QuickEditOverlayPreview(dark: false).makeView()

        #expect(try picture(in: container).insetFrame == nil)
    }

    @Test("a tool that is chosen afterwards has its card where the first display has it")
    func chosenAfterwardsVariant() throws {
        let after = QuickEditOverlayPreview(dark: false, tool: .rectangle, thenChoose: .spotlight)
        let afterwards = try layer(in: after.makeView())
        let at = QuickEditOverlayPreview(dark: false, tool: .spotlight)
        let first = try layer(in: at.makeView())
        // The layer takes the new card in the turn of the main loop that follows.
        for _ in 0..<4 {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        func card(_ layer: QuickEditLayerView) throws -> QuickEditHostingView<AnyView> {
            try #require(layer.subviews.compactMap { $0 as? QuickEditHostingView<AnyView> }.last)
        }
        let moved = try card(afterwards)
        let expected = try card(first)
        #expect(moved.frame == expected.frame)
        #expect(afterwards.cardAppearance.caretX == first.cardAppearance.caretX)
        #expect(!moved.isHidden)
    }
}
