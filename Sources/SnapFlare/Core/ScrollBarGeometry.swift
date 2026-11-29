import CoreGraphics

/// Where the control bar of a scrolling capture goes, and where its parts are inside it (F-101).
///
/// The bar has one size whatever it says, so it never moves or grows while the capture goes on;
/// what does not fit in a line is cut.
enum ScrollBarGeometry {
    /// Where the bar is, relative to the selection.
    enum Side: Equatable, Sendable {
        case below
        case above
        /// Neither side has room: the bar sits at the bottom of the selection itself.
        case inside
    }

    struct Placement: Equatable, Sendable {
        /// In the same coordinates as the selection and the bounds.
        let frame: CGRect
        let side: Side
    }

    /// The three buttons of the bar, left to right.
    enum Button: Equatable, CaseIterable, Sendable {
        case reselect
        case cancel
        case done

        fileprivate var width: CGFloat {
            switch self {
            case .reselect: 70
            case .cancel: 62
            case .done: 60
            }
        }
    }

    static let size = CGSize(width: 480, height: 56)
    /// The room between the selection and a bar outside it.
    static let gap: CGFloat = 10
    /// The room between the bottom edge of the selection and a bar inside it.
    static let inset: CGFloat = 10

    // MARK: - Placement

    /// Where the bar goes for `region`, inside `bounds`, which is the part of the display that
    /// can be used. Below the selection if there is room, else above it, else inside it. The bar
    /// is centered on the selection and kept inside `bounds` from side to side.
    static func placement(
        for region: CGRect, in bounds: CGRect, size: CGSize = Self.size
    ) -> Placement {
        let x = centeredX(on: region.midX, width: size.width, in: bounds)
        let below = region.minY - gap - size.height
        if below >= bounds.minY {
            return Placement(frame: frame(x: x, y: below, size: size), side: .below)
        }
        let above = region.maxY + gap
        if above + size.height <= bounds.maxY {
            return Placement(frame: frame(x: x, y: above, size: size), side: .above)
        }
        let floor = max(region.minY, bounds.minY) + inset
        let y = max(bounds.minY, min(floor, bounds.maxY - size.height))
        return Placement(frame: frame(x: x, y: y, size: size), side: .inside)
    }

    private static func centeredX(on center: CGFloat, width: CGFloat, in bounds: CGRect) -> CGFloat
    {
        guard bounds.width > width else { return bounds.minX }
        return min(max(center - width / 2, bounds.minX), bounds.maxX - width)
    }

    private static func frame(x: CGFloat, y: CGFloat, size: CGSize) -> CGRect {
        CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    // MARK: - Inside the bar

    // The parts are laid out with the origin at the top left corner of the bar and y growing
    // downward, which is how the bar is drawn and how its view takes the mouse.

    /// The room between the parts and the edge of the bar.
    static let padding: CGFloat = 12
    static let buttonHeight: CGFloat = 28
    static let buttonSpacing: CGFloat = 8
    static let iconSide: CGFloat = 16

    /// Where the icon at the left is.
    static var iconFrame: CGRect {
        CGRect(x: padding, y: (size.height - iconSide) / 2, width: iconSide, height: iconSide)
    }

    /// Where the two lines of text are: from the icon to the first button.
    static var textFrame: CGRect {
        let left = iconFrame.maxX + 8
        let right = frame(of: .reselect).minX - padding
        return CGRect(x: left, y: 8, width: right - left, height: size.height - 16)
    }

    /// Where `button` is: the buttons are in a row at the right, `done` last.
    static func frame(of button: Button) -> CGRect {
        var right = size.width - padding
        for next in Button.allCases.reversed() {
            let frame = CGRect(
                x: right - next.width, y: (size.height - buttonHeight) / 2, width: next.width,
                height: buttonHeight)
            if next == button { return frame }
            right = frame.minX - buttonSpacing
        }
        return .zero
    }

    /// The button at `point`, in the coordinates of the bar, if there is one.
    static func button(at point: CGPoint) -> Button? {
        Button.allCases.first { frame(of: $0).contains(point) }
    }
}
