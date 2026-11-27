import CoreGraphics
import Foundation

/// Pure arithmetic of resizing a pin (F-105): the scale a frame has, the snap to the actual size,
/// zooming about a point, dragging a corner or an edge, and what a wheel notch or a pinch means.
///
/// A pin has the shape of its screenshot until an edge is dragged, which changes its width or its
/// height and leaves the other alone, so the picture is stretched. How much taller (above 1) or
/// flatter (below 1) than the screenshot a pin is, is its `stretch`; the corners, the wheel and a
/// pinch keep it. The scale is the width of the pin over the width of the screenshot in points:
/// 1 is the actual size, which only a pin that is not stretched can have.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards.
enum PinResizing {
    /// A scale this close to 1 snaps to it, so that the actual size can be found again without a
    /// gesture of its own.
    static let snapTolerance: CGFloat = 0.03
    /// A pin whose shape is this close to the shape of its screenshot has exactly that shape: a
    /// drag of an edge that comes this close ends there, so that the shape can be found again
    /// without a gesture of its own, and a pin that is almost not stretched is not told apart.
    static let shapeTolerance: CGFloat = 0.02
    /// A notch of a mouse wheel is about 5%.
    static let wheelNotchFactor: CGFloat = 1.05
    /// A trackpad reports its scrolling in points, which come in many small steps.
    static let preciseScrollFactorPerPoint: CGFloat = 1.005
    /// A pinch event never takes more than 90% off at once, so that the factor stays positive.
    static let smallestPinchFactor: CGFloat = 0.1

    /// The scale of a pin that has `frame`, for a screenshot that is `imageSize` large in points.
    static func scale(of frame: CGRect, imageSize: CGSize) -> CGFloat {
        frame.width / max(imageSize.width, 1)
    }

    /// `scale` held inside `range`, and, if `snaps`, made 1 when it is within 3% of it, if 1 is in
    /// the range. A pin that is stretched does not snap: at 1 it would not be at its actual size.
    static func snapped(
        _ scale: CGFloat, in range: ClosedRange<CGFloat>, snaps: Bool = true
    ) -> CGFloat {
        let held = min(max(scale, range.lowerBound), range.upperBound)
        guard snaps, range.contains(1), abs(held - 1) < snapTolerance else { return held }
        return 1
    }

    // MARK: Shape

    /// How much taller (above 1) or flatter (below 1) than its screenshot a pin that has `frame`
    /// is: its height over the height of the screenshot, relative to its width over the width.
    /// Within `shapeTolerance` of 1 it is exactly 1.
    static func stretch(of frame: CGRect, imageSize: CGSize) -> CGFloat {
        let across = frame.width / max(imageSize.width, 1)
        let up = frame.height / max(imageSize.height, 1)
        guard across > 0 else { return 1 }
        let stretch = up / across
        return abs(stretch - 1) < shapeTolerance ? 1 : stretch
    }

    /// Whether the picture of a pin that has `frame` is stretched.
    static func isStretched(_ frame: CGRect, imageSize: CGSize) -> Bool {
        stretch(of: frame, imageSize: imageSize) != 1
    }

    /// The size the pin has at scale 1: the screenshot, taller or flatter by the stretch. Scaling
    /// it by a scale, as the corners, the wheel and a pinch do, keeps what the pin looks like.
    static func shape(of frame: CGRect, imageSize: CGSize) -> CGSize {
        CGSize(
            width: imageSize.width,
            height: imageSize.height * stretch(of: frame, imageSize: imageSize))
    }

    /// What the capsule on a pin says: the share of the width of the screenshot, in whole
    /// percent, and, only for a pin that is stretched, the share of its height.
    struct Percents: Equatable {
        var width: Int
        var height: Int?
    }

    static func percents(of frame: CGRect, imageSize: CGSize) -> Percents {
        let width = percent(scale: scale(of: frame, imageSize: imageSize))
        guard isStretched(frame, imageSize: imageSize) else {
            return Percents(width: width, height: nil)
        }
        return Percents(
            width: width, height: percent(scale: frame.height / max(imageSize.height, 1)))
    }

    // MARK: Frames

    /// The frame of the pin after it has been resized to `scale` (of its shape), with the point
    /// `anchor` staying on the same place of the picture: the point under the pointer for a pinch
    /// or a scroll.
    static func frame(
        _ frame: CGRect, imageSize: CGSize, scaledTo scale: CGFloat, about anchor: CGPoint
    ) -> CGRect {
        let base = Self.shape(of: frame, imageSize: imageSize)
        let size = CGSize(width: base.width * scale, height: base.height * scale)
        let across = size.width / frame.width
        let up = size.height / frame.height
        return CGRect(
            x: anchor.x - (anchor.x - frame.minX) * across,
            y: anchor.y - (anchor.y - frame.minY) * up,
            width: size.width, height: size.height)
    }

    /// The frame of the pin after `corner` has been dragged to `point`: the corner across stays,
    /// the shape of the pin is kept, and the larger of the horizontal and the vertical distance
    /// to the corner across (the vertical one turned into a width by the shape) sets the width, so
    /// that a drag along the diagonal feels right. A pointer on the far side of the corner across
    /// gives the smallest size.
    ///
    /// A corner at the top grows the pin upwards, and not past the `ceiling`, the top of the usable
    /// area: the pin stops there, as a window does at the menu bar, so that the corner across stays
    /// where it is. A pin that is above the ceiling already is not pulled down to it.
    static func frame(
        _ frame: CGRect, imageSize: CGSize, dragging corner: PinGeometry.Corner, to point: CGPoint,
        range: ClosedRange<CGFloat>, ceiling: CGFloat = .infinity
    ) -> CGRect {
        let base = Self.shape(of: frame, imageSize: imageSize)
        let anchor = corner.opposite.point(in: frame)
        let aspect = base.width / max(base.height, 1)
        let horizontal = (point.x - anchor.x) * (corner.isRight ? 1 : -1)
        let vertical = (point.y - anchor.y) * (corner.isTop ? 1 : -1)
        let width = max(horizontal, vertical * aspect, 0)
        var range = range
        if corner.isTop {
            let reach = max(
                (ceiling - anchor.y) / max(base.height, 1), frame.width / max(base.width, 1))
            range = range.lowerBound...max(min(range.upperBound, reach), range.lowerBound)
        }
        let scale = snapped(
            width / max(base.width, 1), in: range,
            snaps: !isStretched(frame, imageSize: imageSize))
        let size = CGSize(width: base.width * scale, height: base.height * scale)
        return CGRect(
            x: corner.isRight ? anchor.x : anchor.x - size.width,
            y: corner.isTop ? anchor.y : anchor.y - size.height,
            width: size.width, height: size.height)
    }

    /// The frame of the pin after `edge` has been dragged to `point`: the edge across stays, the
    /// edge moves to where the pointer is along its own direction, and the other side is not
    /// touched, so the picture is stretched. The pin does not get smaller than 28 points on a
    /// side, or than 64 on its long one, nor larger than the `usable` area on a side; a pin that
    /// is beyond a limit already is not pulled to it. A side that comes within `shapeTolerance`
    /// of the shape of the screenshot goes to exactly that shape.
    ///
    /// The top edge does not go above the `ceiling`, the top of the usable area: it stops there, as
    /// a window does at the menu bar, so that the edge across stays where it is. The other edges
    /// do not look at the ceiling.
    static func frame(
        _ frame: CGRect, imageSize: CGSize, dragging edge: PinGeometry.Edge, to point: CGPoint,
        usable: CGSize, ceiling: CGFloat = .infinity
    ) -> CGRect {
        let changesWidth = edge.changesWidth
        let current = changesWidth ? frame.width : frame.height
        let other = changesWidth ? frame.height : frame.width
        let wanted =
            switch edge {
            case .right: point.x - frame.minX
            case .left: frame.maxX - point.x
            case .top: point.y - frame.minY
            case .bottom: frame.maxY - point.y
            }
        let lower = min(
            current,
            other >= PinGeometry.minimumLongSide
                ? PinGeometry.minimumShortSide : PinGeometry.minimumLongSide)
        let room = edge == .top ? ceiling - frame.minY : .infinity
        let upper = max(current, min(changesWidth ? usable.width : usable.height, room))

        func resized(to length: CGFloat) -> CGRect {
            switch edge {
            case .right:
                CGRect(x: frame.minX, y: frame.minY, width: length, height: frame.height)
            case .left:
                CGRect(x: frame.maxX - length, y: frame.minY, width: length, height: frame.height)
            case .top:
                CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: length)
            case .bottom:
                CGRect(x: frame.minX, y: frame.maxY - length, width: frame.width, height: length)
            }
        }

        let length = min(max(wanted, lower), upper)
        let result = resized(to: length)
        // The length of this side that gives the pin the shape of the screenshot.
        let native =
            changesWidth
            ? other * imageSize.width / max(imageSize.height, 1)
            : other * imageSize.height / max(imageSize.width, 1)
        guard isStretched(result, imageSize: imageSize) == false,
            (lower...upper).contains(native)
        else { return result }
        return resized(to: native)
    }

    /// The frame of the pin at its actual size, with the shape of its screenshot, about its
    /// center, or the nearest the `range` allows.
    static func actualSize(
        _ frame: CGRect, imageSize: CGSize, range: ClosedRange<CGFloat>
    ) -> CGRect {
        let scale = min(max(1, range.lowerBound), range.upperBound)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
            width: size.width, height: size.height)
    }

    /// The factor a scroll event of `deltaY` applies to the scale. A wheel reports lines, a
    /// trackpad points.
    static func scrollFactor(deltaY: CGFloat, precise: Bool) -> CGFloat {
        pow(precise ? preciseScrollFactorPerPoint : wheelNotchFactor, deltaY)
    }

    /// The factor a pinch event applies to the scale; `magnification` is what the event adds.
    static func pinchFactor(magnification: CGFloat) -> CGFloat {
        max(smallestPinchFactor, 1 + magnification)
    }

    /// One step of a zoom gesture. A gesture is made of many small steps, and a step that
    /// lands inside the snap zone would be lost if the next one started from the snapped scale,
    /// so the gesture keeps the scale it would have without snapping, `rawScale`, and shows the
    /// snapped `scale`. A pin that is stretched has no snap (`snaps`). The raw scale stays inside
    /// the range, so there is nothing to undo when a gesture goes beyond it.
    static func zoomStep(
        rawScale: CGFloat, factor: CGFloat, in range: ClosedRange<CGFloat>, snaps: Bool = true
    ) -> (rawScale: CGFloat, scale: CGFloat) {
        let raw = min(max(rawScale * factor, range.lowerBound), range.upperBound)
        return (raw, snapped(raw, in: range, snaps: snaps))
    }

    /// The scale in whole percent, as the capsule on the pin shows it.
    static func percent(scale: CGFloat) -> Int {
        Int((scale * 100).rounded())
    }
}
