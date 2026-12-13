import AppKit
import Testing

@testable import SnapFlare

/// How the editor window is made so that it has one bar (M10.4), and what is measured on it. The
/// windows are made and never shown.
@MainActor
@Suite("EditorWindowChrome")
struct EditorWindowChromeTests {
    private func makeWindow() -> EditorWindow {
        _ = NSApplication.shared
        let window = EditorWindow(
            contentRect: CGRect(origin: .zero, size: EditorGeometry.minimumContentSize),
            styleMask: EditorWindowChrome.styleMask, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("the window has the three lights, and a content that reaches up under the bar")
    func styleMask() {
        let mask = EditorWindowChrome.styleMask
        #expect(mask.contains(.titled))
        #expect(mask.contains(.closable))
        #expect(mask.contains(.miniaturizable))
        #expect(mask.contains(.resizable))
        #expect(mask.contains(.fullSizeContentView))
    }

    @Test("the title bar is clear, has no title and no line, and the toolbar is empty and unified")
    func configure() {
        let window = makeWindow()
        EditorWindowChrome.configure(window)

        #expect(window.titlebarAppearsTransparent)
        #expect(window.titleVisibility == .hidden)
        #expect(window.titlebarSeparatorStyle == .none)
        #expect(window.toolbarStyle == .unified)
        #expect(window.toolbar?.items.isEmpty == true)
        #expect(window.toolbar?.isVisible == true)
        // The title is the window's for the window list and VoiceOver, though it is not drawn.
        window.title = "Edit Screenshot"
        #expect(window.title == "Edit Screenshot")
    }

    @Test("the green light is there and grey: the window cannot be maximized or taken full screen")
    func zoomLightIsGrey() throws {
        let window = makeWindow()
        EditorWindowChrome.configure(window)

        let zoom = try #require(window.standardWindowButton(.zoomButton))
        #expect(!zoom.isEnabled)
        // The other two lights work as they did.
        #expect(try #require(window.standardWindowButton(.closeButton)).isEnabled)
        #expect(try #require(window.standardWindowButton(.miniaturizeButton)).isEnabled)
    }

    @Test("a zoom that does not come from the light, a menu or a call, leaves the frame as it is")
    func zoomDoesNothing() {
        let window = makeWindow()
        EditorWindowChrome.configure(window)
        let frame = CGRect(x: 100, y: 100, width: 900, height: 700)
        window.setFrame(frame, display: false)

        window.zoom(nil)

        #expect(window.frame == frame)
        #expect(!window.isZoomed)
    }

    @Test("a window that was made and laid out has a bar and lights that can be believed")
    func measuredOnAWindow() throws {
        let window = makeWindow()
        EditorWindowChrome.configure(window)

        let raw = EditorWindowChrome.rawMeasure(window)
        #expect(EditorChrome.plausibleBarHeights.contains(raw.barHeight), "\(raw.barHeight)")
        let lights = try #require(raw.lightsRight)
        #expect(
            EditorChrome.plausibleLeadingInsets.contains(lights + EditorChrome.lightsGap),
            "\(lights)")

        let chrome = EditorWindowChrome.measure(window)
        #expect(chrome == EditorChrome.measured(barHeight: raw.barHeight, lightsRight: lights))
        #expect(chrome.leadingInset > lights)
        // Not the fallback by luck: this is the height the system gives on macOS 26. (The lights
        // are not asserted: in the process of the tests they end at 79, and in a window of the
        // application the probe in F-005 saw them end at 73.)
        if #available(macOS 26, *) {
            #expect(chrome.barHeight == EditorChrome.standard.barHeight)
        }
    }

    @Test("the numbers do not depend on the size the window is asked about at")
    func measuredAtAnySize() {
        let small = makeWindow()
        EditorWindowChrome.configure(small)
        let large = makeWindow()
        EditorWindowChrome.configure(large)
        large.setContentSize(CGSize(width: 1400, height: 900))
        #expect(EditorWindowChrome.measure(small) == EditorWindowChrome.measure(large))
    }

    /// A content view that counts how many times it is laid out.
    private final class CountingView: NSView {
        private(set) var layouts = 0

        override func layout() {
            layouts += 1
            super.layout()
        }
    }

    @Test("the content is laid out before the window is measured: before that the numbers lie")
    func contentIsLaidOutBeforeMeasuring() {
        let window = makeWindow()
        EditorWindowChrome.configure(window)
        let content = CountingView(
            frame: CGRect(origin: .zero, size: EditorGeometry.minimumContentSize))
        window.contentView = content
        content.needsLayout = true
        let before = content.layouts

        _ = EditorWindowChrome.rawMeasure(window)

        #expect(content.layouts > before)
    }

    @Test("a light that is not in the window is not believed: there is no inset to go by")
    func lightOutsideTheWindow() {
        let window = makeWindow()
        EditorWindowChrome.configure(window)
        window.standardWindowButton(.zoomButton)?.removeFromSuperview()

        #expect(EditorWindowChrome.rawMeasure(window).lightsRight == nil)
        // The bar is still believed, and the inset is the standard one.
        let chrome = EditorWindowChrome.measure(window)
        #expect(chrome.leadingInset == EditorChrome.standard.leadingInset)
    }

    @Test("a window that was not configured has no bar to speak of: the measure is a standard one")
    func notConfigured() {
        let window = makeWindow()
        // A title bar of 28 points is not a bar of the height of a toolbar.
        let chrome = EditorWindowChrome.measure(window)
        #expect(EditorChrome.plausibleBarHeights.contains(chrome.barHeight))
        #expect(EditorChrome.plausibleLeadingInsets.contains(chrome.leadingInset))
    }
}
