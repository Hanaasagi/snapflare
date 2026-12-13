import AppKit

/// What a double click on the bar does: what the user chose in the system settings for a double
/// click on the title bar of a window, as far as this window can do it (M10.4). The window cannot
/// be zoomed, so a double click that would is a double click that does nothing, which is what the
/// title bar of a window that cannot be zoomed does.
enum TitleBarDoubleClick: Equatable, Sendable {
    case minimize
    case nothing

    /// The action for the value of the setting `AppleActionOnDoubleClick`: `Minimize` minimizes.
    /// `Maximize`, `None`, a setting that was never made and a name this does not know are
    /// nothing.
    init(setting: String?) {
        self = setting == "Minimize" ? .minimize : .nothing
    }

    /// The action the user chose: the system keeps it in the global preferences.
    static var current: TitleBarDoubleClick {
        let setting = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
        return TitleBarDoubleClick(setting: setting)
    }
}

/// What the bar is on, where it has no button: the window is taken hold of here, as it is by its
/// title bar. The window has no title bar besides the bar (M10.4), and the bar is a view of the
/// app's, so the press and the double click are answered here.
///
/// The view is behind the bar. The bar's buttons take the clicks that are on them; the rest of the
/// bar does not take any, and they come here (ADR-041, probe).
final class EditorBarDragView: NSView {
    /// What a double click does; the user's setting unless a test says otherwise.
    var doubleClickAction: () -> TitleBarDoubleClick = { .current }

    /// The window is moved by `performDrag`, which also follows the mouse up.
    override var mouseDownCanMoveWindow: Bool { false }

    /// A click that brings the window to the front is a click on the bar as well.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            switch doubleClickAction() {
            case .minimize: window.performMiniaturize(nil)
            case .nothing: break
            }
        } else {
            window.performDrag(with: event)
        }
    }
}
