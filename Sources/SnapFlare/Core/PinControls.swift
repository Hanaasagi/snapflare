import CoreGraphics

/// Pure geometry of what is drawn on a pin while the pointer is over it (F-105): the button that
/// unpins it, the handle that drags the picture out, the corners and the edges that resize it
/// (which are not drawn, but light up where the pointer is), and what is under a point. What is
/// drawn and what is hit share these numbers, so they cannot drift apart.
///
/// Everything is in the coordinates of the pin itself, whose `bounds` start at the origin. Rects
/// follow AppKit: the origin is the bottom-left corner, and `y` grows upwards.
enum PinControls {
    /// What a pin of a given size has room for.
    enum Mode: Equatable {
        /// Every control, with the handle spelled out.
        case full
        /// The unpin button, and a handle that is only an icon.
        case compact
        /// Nothing is drawn, not even buttons: the pin is a strip too thin for them.
        case none
    }

    /// What a point on a pin belongs to.
    enum Target: Equatable {
        case unpin
        case dragHandle
        case corner(PinGeometry.Corner)
        case edge(PinGeometry.Edge)
        case body

        /// Whether a press on it resizes the pin.
        var resizes: Bool {
            switch self {
            case .corner, .edge: true
            case .unpin, .dragHandle, .body: false
            }
        }
    }

    /// How the badge that says a drag was accepted looks.
    enum BadgeStyle: Equatable {
        /// A check mark and words.
        case text
        /// A check mark in a circle.
        case checkOnly
    }

    /// A pin at least this large is `Mode.full`.
    static let fullMinimumSize = CGSize(width: 120, height: 80)
    /// A pin with a shorter side than this is `Mode.none`.
    static let compactMinimumShortSide: CGFloat = 28

    /// The full pin: the unpin button is a circle this wide, this far from the top and right edges.
    static let unpinDiameter: CGFloat = 24
    static let fullInset: CGFloat = 8
    /// The handle is a capsule, centered above the bottom edge, wide enough for its icon and its
    /// words, in either language, with room for the round ends.
    static let handleSize = CGSize(width: 84, height: 24)
    /// The corner of a full pin that resizes it, and the edge, which is this thick between the
    /// corners.
    static let cornerHitSize: CGFloat = 14
    static let edgeHitSize: CGFloat = 8

    /// The compact pin: both the unpin button and the handle are circles this wide, this far from
    /// the edges.
    static let compactButtonDiameter: CGFloat = 20
    static let compactInset: CGFloat = 4
    static let compactCornerHitSize: CGFloat = 10
    static let compactEdgeHitSize: CGFloat = 6
    /// Two compact buttons, with an edge on each side and a gap between them, take this much room
    /// in one direction. A compact pin that is shorter than that has the handle beside the unpin
    /// button instead of below it, and one that is not even that wide has no handle.
    static let compactTwoButtonsExtent = 3 * compactInset + 2 * compactButtonDiameter

    /// The percentage of a resize is not shown on a pin narrower than this, and two of them, for
    /// a pin that is stretched, not on one narrower than the second.
    static let percentMinimumWidth: CGFloat = 80
    static let stretchedPercentMinimumWidth: CGFloat = 120

    /// A full pin narrower than this shows the check mark of the badge without words: with the
    /// words it would come within 8 points of the unpin button.
    static let droppedBadgeTextMinimumWidth: CGFloat = 160

    /// The picture that follows the pointer in a drag out has this long a side at most.
    static let dragImageMaximumSide: CGFloat = 240

    /// Where on the picture that follows the pointer the pointer is, for a drag from the handle:
    /// in the middle.
    static let handleGrip = CGPoint(x: 0.5, y: 0.5)

    // MARK: Layout

    static func mode(for size: CGSize) -> Mode {
        if min(size.width, size.height) < compactMinimumShortSide { return .none }
        if size.width >= fullMinimumSize.width, size.height >= fullMinimumSize.height {
            return .full
        }
        return .compact
    }

    /// How far the buttons and the badge are from the edges of a pin of `size`.
    static func edgeInset(for size: CGSize) -> CGFloat {
        mode(for: size) == .full ? fullInset : compactInset
    }

    /// The unpin button, in the top-right corner; nil if the pin is too thin for buttons.
    static func unpinFrame(in bounds: CGRect) -> CGRect? {
        let diameter: CGFloat
        switch mode(for: bounds.size) {
        case .full: diameter = unpinDiameter
        case .compact: diameter = compactButtonDiameter
        case .none: return nil
        }
        let inset = edgeInset(for: bounds.size)
        return CGRect(
            x: bounds.maxX - inset - diameter, y: bounds.maxY - inset - diameter,
            width: diameter, height: diameter)
    }

    /// The handle that drags the picture out: a capsule in the middle of the bottom edge, or a
    /// circle in the bottom-right corner of a compact pin, or left of the unpin button where the
    /// pin is too short for the two to be one above the other; nil if there is no room for it.
    /// A pin without a handle can still be dragged out with the Option key.
    static func dragHandleFrame(in bounds: CGRect) -> CGRect? {
        switch mode(for: bounds.size) {
        case .full:
            return CGRect(
                x: bounds.midX - handleSize.width / 2, y: bounds.minY + fullInset,
                width: handleSize.width, height: handleSize.height)
        case .compact:
            if bounds.height >= compactTwoButtonsExtent {
                return CGRect(
                    x: bounds.maxX - compactInset - compactButtonDiameter,
                    y: bounds.minY + compactInset,
                    width: compactButtonDiameter, height: compactButtonDiameter)
            }
            guard bounds.width >= compactTwoButtonsExtent else { return nil }
            return CGRect(
                x: bounds.maxX - 2 * (compactInset + compactButtonDiameter),
                y: bounds.maxY - compactInset - compactButtonDiameter,
                width: compactButtonDiameter, height: compactButtonDiameter)
        case .none:
            return nil
        }
    }

    /// Where a press resizes the pin, keeping its shape. A corner area takes at most a quarter of
    /// the pin, so that the four never overlap, and exists in every mode: a thin strip can still
    /// be resized.
    static func cornerHitArea(_ corner: PinGeometry.Corner, in bounds: CGRect) -> CGRect {
        let side = cornerSide(in: bounds)
        return CGRect(
            x: corner.isRight ? bounds.maxX - side : bounds.minX,
            y: corner.isTop ? bounds.maxY - side : bounds.minY,
            width: side, height: side)
    }

    /// Where a press stretches the pin in one direction: the strip along an edge between the two
    /// corner areas, so that no point belongs to a corner and an edge, or to two edges. Like the
    /// corners, it exists in every mode, and is never thicker than half the pin.
    static func edgeHitArea(_ edge: PinGeometry.Edge, in bounds: CGRect) -> CGRect {
        let wanted = mode(for: bounds.size) == .full ? edgeHitSize : compactEdgeHitSize
        let corner = cornerSide(in: bounds)
        if edge.changesWidth {
            let thickness = min(wanted, bounds.width / 2)
            return CGRect(
                x: edge == .left ? bounds.minX : bounds.maxX - thickness,
                y: bounds.minY + corner, width: thickness,
                height: max(0, bounds.height - 2 * corner))
        }
        let thickness = min(wanted, bounds.height / 2)
        return CGRect(
            x: bounds.minX + corner, y: edge == .bottom ? bounds.minY : bounds.maxY - thickness,
            width: max(0, bounds.width - 2 * corner), height: thickness)
    }

    /// Where the border lights up while the pointer is on `target`: the area where a press would
    /// take hold of it. Nil for what is not on the border.
    static func zoneFrame(_ target: Target, in bounds: CGRect) -> CGRect? {
        switch target {
        case .corner(let corner): cornerHitArea(corner, in: bounds)
        case .edge(let edge): edgeHitArea(edge, in: bounds)
        case .unpin, .dragHandle, .body: nil
        }
    }

    private static func cornerSide(in bounds: CGRect) -> CGFloat {
        let wanted = mode(for: bounds.size) == .full ? cornerHitSize : compactCornerHitSize
        return min(wanted, bounds.width / 2, bounds.height / 2)
    }

    // MARK: Hit testing

    /// What is under `point`. A control that is drawn above another one takes the point: the
    /// unpin button, then the handle, then a corner, then an edge, then the picture. So the
    /// top-right corner area gives the part it shares with the unpin button to the button.
    static func target(at point: CGPoint, in bounds: CGRect) -> Target {
        if let frame = unpinFrame(in: bounds), frame.contains(point) { return .unpin }
        if let frame = dragHandleFrame(in: bounds), frame.contains(point) { return .dragHandle }
        for corner in PinGeometry.Corner.allCases
        where cornerHitArea(corner, in: bounds).contains(point) {
            return .corner(corner)
        }
        for edge in PinGeometry.Edge.allCases where edgeHitArea(edge, in: bounds).contains(point) {
            return .edge(edge)
        }
        return .body
    }

    // MARK: Capsule and badge

    /// Whether the percentage capsule has room on a pin that is `width` wide. A pin that is
    /// stretched has two percentages to show, the share of its width and the share of its height.
    static func showsPercent(inWidth width: CGFloat, isStretched: Bool = false) -> Bool {
        width >= (isStretched ? stretchedPercentMinimumWidth : percentMinimumWidth)
    }

    /// How the badge of an accepted drag looks on a pin of `size`; nil if the pin is too thin for it.
    static func droppedBadgeStyle(for size: CGSize) -> BadgeStyle? {
        switch mode(for: size) {
        case .full: size.width >= droppedBadgeTextMinimumWidth ? .text : .checkOnly
        case .compact: .checkOnly
        case .none: nil
        }
    }

    // MARK: Dragging out

    /// The size of the picture that follows the pointer: the pin's own, or smaller to have a
    /// long side of at most 240 points, so that it does not hide where it is dropped.
    static func dragImageSize(for pinSize: CGSize) -> CGSize {
        let scale = min(1, dragImageMaximumSide / max(pinSize.width, pinSize.height, 1))
        return CGSize(width: pinSize.width * scale, height: pinSize.height * scale)
    }

    /// Where on a pin of `bounds` a press at `point` is, as a share of its width and height: the
    /// grip on the picture that follows the pointer. A press outside is held at the edge.
    static func grip(at point: CGPoint, in bounds: CGRect) -> CGPoint {
        CGPoint(
            x: min(max((point.x - bounds.minX) / max(bounds.width, 1), 0), 1),
            y: min(max((point.y - bounds.minY) / max(bounds.height, 1), 0), 1))
    }

    /// The frame of the picture that follows the pointer, which holds it at `grip`.
    static func dragImageFrame(size: CGSize, pointer: CGPoint, holding grip: CGPoint) -> CGRect {
        CGRect(
            x: pointer.x - grip.x * size.width, y: pointer.y - grip.y * size.height,
            width: size.width, height: size.height)
    }
}
