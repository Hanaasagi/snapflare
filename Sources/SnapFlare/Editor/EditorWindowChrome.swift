import AppKit

/// How the editor window is made so that it has one bar, with the traffic lights in the middle of
/// it, and how high that bar is (M10.4, ADR-041).
///
/// The content of the window reaches up under the title bar (`fullSizeContentView`), the title bar
/// is clear and has no title, and the window has a toolbar that is empty. The toolbar is not for
/// its items, there are none; it is what makes the system put the traffic lights in the middle
/// of a bar of the height of a toolbar, 52 points on macOS 26. The bar itself is the app's view
/// (`EditorMainBar`). Everything here is public AppKit.
///
/// The window cannot be maximized or taken full screen, and its green light is drawn grey, as it
/// is in the windows of other editors of pictures: a window that is as large as its picture and
/// the display allow has nothing to gain from more, and the layer of the attributes and the bar
/// are laid out for a window that is not the whole screen (M10.4, 2026-12-13).
@MainActor
enum EditorWindowChrome {
    /// The title bar with the three traffic lights, and content that reaches up to the top. Without
    /// `.miniaturizable` the yellow light is drawn grey and does nothing, which looked like a
    /// missing light (L4, 2026-11-24).
    static let styleMask: NSWindow.StyleMask = [
        .titled, .closable, .miniaturizable, .resizable, .fullSizeContentView,
    ]

    /// Makes `window` a window with the one bar. The title stays the window's, for the window
    /// list, Mission Control and VoiceOver; it is not drawn.
    static func configure(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        // Icons only: with the default display mode the empty toolbar keeps room for the labels
        // of items it does not have, and the bar is 66 points high instead of 52.
        let toolbar = NSToolbar(identifier: "io.github.hanaasagi.snapflare.editor-bar")
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        // After the toolbar, which the system lays the lights out again for. The light stays where
        // it is, and is grey: a window that is resizable has a zoom light that works, unless it
        // is told not to.
        window.standardWindowButton(.zoomButton)?.isEnabled = false
    }

    /// How high the bar of `window` is, and how far in the traffic lights reach. It has to be
    /// asked once, with the window made and its content laid out: before that the numbers are
    /// wrong, and with the toolbar hidden, or the window full screen, the height of the bar is
    /// not what it is on the screen (probe, macOS 26.6.2).
    static func measure(_ window: NSWindow) -> EditorChrome {
        let (height, lightsRight) = rawMeasure(window)
        return EditorChrome.measured(barHeight: height, lightsRight: lightsRight)
    }

    /// What the window says, before it is believed: the height of what is above the part of the
    /// content that the system lays out, and where the zoom light ends.
    static func rawMeasure(_ window: NSWindow) -> (barHeight: CGFloat, lightsRight: CGFloat?) {
        window.contentView?.layoutSubtreeIfNeeded()
        let height = window.frame.height - window.contentLayoutRect.maxY
        let right = window.standardWindowButton(.zoomButton).flatMap { button -> CGFloat? in
            guard button.superview != nil else { return nil }
            return button.convert(button.bounds, to: nil).maxX
        }
        return (height, right)
    }
}
