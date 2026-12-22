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
    /// The share of the actual size that the pin has, in percent, while it is being resized: of
    /// its width, and, only if an edge stretched the picture, of its height too.
    var percent: Int?
    var heightPercent: Int?
    /// The badge that says a drop was accepted.
    var showsDropBadge = false
    /// What the pointer is over, or what is being dragged to resize the pin. A corner or an edge
    /// that resizes lights up on the border, for the pointer of an app that is not in front
    /// cannot change into a resize cursor (ADR-023).
    var zone: PinControls.Target?
    /// Set when the pin appeared where the selection was: its border breathes for a few seconds
    /// (F-020). It is not the pointer's, so it neither shows the border nor the controls.
    var arrival: PinArrival?

    /// Whether the unpin button and the drag-out handle are drawn.
    var showsControls: Bool {
        isHovering && !isMoving && !isDragSource
    }

    /// Whether the border is drawn around the picture, so that the pin can be told from a
    /// background of the same color as its picture. It stays while the pin is moved, which is a
    /// time the edge matters, and goes while the picture is dragged out of the pin.
    var showsBorder: Bool {
        isHovering && !isDragSource
    }

    /// Whether the corner or the edge of `zone` lights up.
    var showsZone: Bool {
        showsBorder && zone?.resizes == true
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

    /// The border of a pin the pointer is over: a light line outside and a dark one inside, so
    /// that one of them shows on any background and next to any picture. The part of it where a
    /// press would resize the pin is drawn in the accent color, this thick.
    static let borderLightWidth: CGFloat = 2
    static let borderLightOpacity = 0.9
    static let borderDarkWidth: CGFloat = 1
    static let borderDarkOpacity = 0.45
    static let zoneWidth: CGFloat = 4

    /// The symbol of the drag-out handle. The unpin button is the cross of the bars
    /// (`EditorIcon.cancel`), the one that is on the thumbnail.
    static let dragOutSymbol = "arrow.up.forward.app"

    /// How large the cross on the unpin button is, in points: 16 on the button of a large pin and
    /// 14 on the smaller one of a compact pin, a line of 1.3 and 1.2 points, which is the weight
    /// of the symbols of the system beside it.
    static func unpinGlyphSize(forDiameter diameter: CGFloat) -> CGFloat {
        diameter > PinControls.compactButtonDiameter ? 16 : 14
    }

    /// The border that breathes on a pin that has just arrived: a ring this thick, in the accent
    /// color, along the edge, a light line just inside it, and bands that are wider and fainter,
    /// so that the light fades away into the picture, which a blur would do at the price of
    /// drawing the whole pin again for each frame.
    static let arrivalRingWidth: CGFloat = 3
    static let arrivalLightWidth: CGFloat = 1
    static let arrivalLightOpacity = 0.9
    static let arrivalHalo: [(width: CGFloat, opacity: Double)] = [
        (16, 0.07), (13, 0.09), (10, 0.12), (7.5, 0.16), (5.5, 0.22),
    ]

    /// The radius of the corners of a pin of `size`: 10 points, or half of the shorter side where
    /// a pin is too small for that.
    static func cornerRadius(for size: CGSize) -> CGFloat {
        min(cornerRadius, min(size.width, size.height) / 2)
    }

    /// What the capsule says: "75%", or "75% × 50%" for a pin whose picture is stretched, the share
    /// of its width and then the share of its height. Numbers and symbols only, so it is the same
    /// in every language.
    static func percentText(width: Int, height: Int?) -> String {
        guard let height else { return "\(width)%" }
        return "\(width)% × \(height)%"
    }

    /// The same rect in SwiftUI's coordinates, whose origin is the top-left corner, for a rect
    /// that follows AppKit, as `PinControls` does.
    static func flipped(_ rect: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height)
    }
}
