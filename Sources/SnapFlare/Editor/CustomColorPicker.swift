import AppKit

/// Where the user picks the color of a custom background (F-005, M10.3, after the acceptance),
/// as far as the editor goes: the color panel of the system, behind a protocol so that a test
/// puts a stand-in where the panel would be shown on the screen.
@MainActor
protocol CustomColorPicking: AnyObject {
    /// Whether this picker has the color panel on the screen. The user is in the middle of a
    /// choice there, which the panel of the decoration going away would leave in the air.
    var isShowing: Bool { get }

    /// Shows the color panel with `color` in it. From then on every color the user picks goes to
    /// `onPick`, while it is being dragged and not only when it is let go, until the panel is
    /// closed or another picker takes it. The color that is shown at first is not a pick.
    func show(color: DecorationColor, onPick: @escaping (DecorationColor) -> Void)

    /// Lets go of the color panel, and closes it, if this picker has it.
    func dismiss()
}

/// The color panel that the whole application shares, taken for one editor window at a time: the
/// last picker that showed it has it, and the picks of the user go to that one.
///
/// It is a thin layer on `NSColorPanel`, and needs a screen to be tried on, so the L4 steps of
/// F-005 cover it; what is done with the colors is the editor's, and tested there.
@MainActor
final class SystemColorPicker: NSObject, CustomColorPicking {
    private var onPick: ((DecorationColor) -> Void)?
    /// The last color that was shown or picked, which is not told again.
    private var last: DecorationColor?
    /// The picker that the color panel is the one of now. The panel does not say who its target
    /// is, so it is kept here.
    private static weak var owner: SystemColorPicker?

    private var panel: NSColorPanel { NSColorPanel.shared }

    var isShowing: Bool { panel.isVisible && Self.owner === self }

    func show(color: DecorationColor, onPick: @escaping (DecorationColor) -> Void) {
        self.onPick = onPick
        last = color
        // Nothing is listening while the panel is given its color, so that giving it one is not
        // taken for the user's pick.
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = color.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        Self.owner = self
        panel.orderFront(nil)
    }

    func dismiss() {
        onPick = nil
        last = nil
        guard Self.owner === self else { return }
        Self.owner = nil
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.close()
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        guard let picked = DecorationColor(nsColor: sender.color), picked != last else { return }
        last = picked
        onPick?(picked)
    }
}

extension DecorationColor {
    /// The color that `color` is in sRGB, which is what a picture is drawn in; nil for a color
    /// that is not one color, as a pattern of a picture is. A component that lies outside sRGB,
    /// as the colors of some displays do, is brought to the nearest end of it.
    init?(nsColor color: NSColor) {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        self.init(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent)
    }

    /// The color as the color panel is given it: in sRGB, and opaque.
    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255,
            alpha: 1)
    }
}
