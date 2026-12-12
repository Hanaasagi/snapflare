import Foundation

@testable import SnapFlare

/// What takes the place of the color panel of the system in a test: nothing is shown on the
/// screen, and the test says when the user picks a color and when the panel is closed.
@MainActor
final class FakeColorPicker: CustomColorPicking {
    /// Whether the panel is on the screen, as far as this picker has it.
    var isShowing = false
    /// The color of every time the panel was shown.
    private(set) var shown: [DecorationColor] = []
    /// How many times the picker was told to let go.
    private(set) var dismissals = 0
    private var onPick: ((DecorationColor) -> Void)?

    func show(color: DecorationColor, onPick: @escaping (DecorationColor) -> Void) {
        shown.append(color)
        self.onPick = onPick
        isShowing = true
    }

    func dismiss() {
        dismissals += 1
        onPick = nil
        isShowing = false
    }

    /// The user picks `color` in the panel, which does nothing when it was not shown.
    func pick(_ color: DecorationColor) {
        onPick?(color)
    }
}
