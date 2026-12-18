import AppKit

/// What `LaunchWindows` needs to know of a window, and do to it. `NSWindow` is the real one; a
/// test passes its own.
@MainActor
protocol LaunchWindow: AnyObject {
    var isVisible: Bool { get }
    /// Whether it has a title bar, as a window the user opens has and the drawer's panels do not.
    var isTitledWindow: Bool { get }
    var isPanelWindow: Bool { get }
    /// Takes it off the screen without closing it.
    func takeOffScreen()
}

extension NSWindow: LaunchWindow {
    var isTitledWindow: Bool { styleMask.contains(.titled) }
    var isPanelWindow: Bool { self is NSPanel }
    func takeOffScreen() { orderOut(nil) }
}

/// Takes away the window that SwiftUI opens by itself when the app starts. See F-015.
///
/// An app whose only scene is `Settings` gets the Settings window opened at launch (measured on
/// macOS 26.6.2). A cold start is for the notice that says SnapFlare is running; it would be no
/// use to the user to have Settings come up on every start. The window is ordered out, not
/// closed: it stays what it is, and the first request to open Settings brings up this one.
enum LaunchWindows {
    /// Orders out every window that is on screen, has a title bar and is not a panel, and says how
    /// many there were. At launch the only one is the window of the `Settings` scene.
    @MainActor
    @discardableResult
    static func hideOpenedByTheFramework(_ windows: [any LaunchWindow]) -> Int {
        let opened = windows.filter { $0.isVisible && $0.isTitledWindow && !$0.isPanelWindow }
        for window in opened { window.takeOffScreen() }
        return opened.count
    }
}
