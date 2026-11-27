import CoreGraphics

/// What a pin looks like at one moment (F-105). The owner of the pin changes it as the mouse does
/// things, and `PinView` draws it, so the view needs no state of its own.
struct PinLook: Equatable {
    /// The pointer is over the pin.
    var isHovering = false
    /// The pin is being moved: nothing is drawn over the picture while it is.
    var isMoving = false
    /// The picture is being dragged out. The pin stays where it is and is faded, as the original
    /// the copy was taken from.
    var isDragSource = false
    /// The share of the actual size that the pin has, in percent, while it is being resized.
    var percent: Int?
    /// The badge that says a drop was accepted.
    var showsDropBadge = false

    /// Whether the unpin button, the drag-out handle and the corner marks are drawn.
    var showsControls: Bool {
        isHovering && !isMoving && !isDragSource
    }
}

/// The numbers `PinView` draws with, and the small calculations that turn the geometry of
/// `PinControls` into what is drawn.
enum PinAppearance {
    /// The rounded corners, like the thumbnail's.
    static let cornerRadius: CGFloat = 10
    /// How opaque the black under the buttons, the handle, the badge and the percentage is. The
    /// same as on the thumbnail, so they read on a white screenshot and on a black one.
    static let chromeOpacity = 0.6
    /// How opaque the picture of a pin is while it is dragged out.
    static let sourceOpacity = 0.45

    /// The controls fade in quickly and out slowly, after a pause, so that a pointer sliding from
    /// one button to another does not make them flicker.
    static let controlsFadeIn = 0.12
    static let controlsFadeOut = 0.15
    static let controlsFadeOutDelay = 0.2
    static let sourceFade = 0.15
    static let percentFade = 0.2
    static let badgeFade = 0.3

    /// How far the L of a corner mark is from the two edges.
    static let cornerMarkInset: CGFloat = 4

    /// The symbols of the buttons.
    static let unpinSymbol = "pin.slash"
    static let dragOutSymbol = "arrow.up.forward.app"

    /// The radius of the corners of a pin of `size`: 10 points, or half of the shorter side where
    /// a pin is too small for that.
    static func cornerRadius(for size: CGSize) -> CGFloat {
        min(cornerRadius, min(size.width, size.height) / 2)
    }

    /// The same rect in SwiftUI's coordinates, whose origin is the top-left corner, for a rect
    /// that follows AppKit, as `PinControls` does.
    static func flipped(_ rect: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Where the L of the mark in `corner` is on a pin of `size`, in SwiftUI's coordinates; nil
    /// where the pin has no marks. It is the mark's square moved inwards, so that it stays within
    /// the corner area that a press resizes and clear of the rounded corner.
    static func cornerMarkFrame(_ corner: PinGeometry.Corner, in size: CGSize) -> CGRect? {
        let bounds = CGRect(origin: .zero, size: size)
        guard let mark = PinControls.cornerMarkFrame(corner, in: bounds) else { return nil }
        return flipped(mark, in: size).offsetBy(
            dx: corner.isRight ? -cornerMarkInset : cornerMarkInset,
            dy: corner.isTop ? cornerMarkInset : -cornerMarkInset)
    }
}
