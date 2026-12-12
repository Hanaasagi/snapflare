import AppKit
import SwiftUI

/// A place that takes a press of the mouse, for the small things of the editor that are chosen
/// with one: the swatches and the wallpaper of the panel of the decoration, and the tab that
/// brings the panel in (F-005, M10.3).
///
/// It acts at the moment the button goes down. A SwiftUI `Button` waits for the button to come up
/// again over its picture, and does nothing when the pointer has left the picture by then: a
/// swatch is 50 × 30 points, and a press that drifted a point or two before it was let go, or
/// that landed in the gap between two swatches, was lost. Here the press is what counts, wherever
/// the button is let go.
///
/// The area is as large as the frame it is laid over, and how large that is, is the business of
/// whoever lays it: over a swatch and half of the gaps round it, the areas of a grid take every
/// point of it between them. It draws nothing, and it is not what VoiceOver and the keys use: the
/// control it is laid over is. The mouse belongs to AppKit here, as it does for the thumbnails and
/// the tiles of the recents, because that is the part that does not depend on what the views of
/// SwiftUI around it are doing with the same press.
struct PressArea: NSViewRepresentable {
    /// What the press does.
    let action: () -> Void
    /// What the tooltip says, in the language of the window; nil for none.
    var tooltip: String?

    func makeNSView(context: Context) -> PressAreaView {
        PressAreaView()
    }

    func updateNSView(_ view: PressAreaView, context: Context) {
        view.onPress = action
        view.isEnabled = context.environment.isEnabled
        view.toolTip = tooltip
    }
}

/// The view of a `PressArea`.
final class PressAreaView: NSView {
    /// What a press does.
    var onPress: () -> Void = {}
    /// Whether a press does anything. A disabled area still takes the press, so that it does not
    /// fall through to what is under it.
    var isEnabled = true

    override var mouseDownCanMoveWindow: Bool { false }

    /// A press on it is for it, also when the window was not the one in front: the same as a
    /// button of a toolbar.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        onPress()
    }

    // The press is done at the mouse-down; the rest of it is not for the views behind this one.
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
}
