import CoreGraphics
import Foundation

/// Pure arithmetic of resizing a pin (F-105): the scale a frame has, the snap to the actual size,
/// zooming about a point, dragging a corner, and what a wheel notch or a pinch means. A pin keeps
/// the shape of its screenshot, so everything here is about one number, the scale, which is the
/// width of the pin over the width of the screenshot in points: 1 is the actual size.
///
/// Rects follow AppKit: the origin is the bottom-left corner, and `y` grows upwards.
enum PinResizing {
    /// A scale this close to 1 snaps to it, so that the actual size can be found again without a
    /// gesture of its own.
    static let snapTolerance: CGFloat = 0.03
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

    /// `scale` held inside `range`, and made 1 when it is within 3% of it, if 1 is in the range.
    static func snapped(_ scale: CGFloat, in range: ClosedRange<CGFloat>) -> CGFloat {
        let held = min(max(scale, range.lowerBound), range.upperBound)
        guard range.contains(1), abs(held - 1) < snapTolerance else { return held }
        return 1
    }

    /// The frame of the pin after it has been resized to `scale`, with the point `anchor` staying
    /// on the same place of the picture: the point under the pointer for a pinch or a scroll, the
    /// center for the actual size.
    static func frame(
        _ frame: CGRect, imageSize: CGSize, scaledTo scale: CGFloat, about anchor: CGPoint
    ) -> CGRect {
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let ratio = size.width / frame.width
        return CGRect(
            x: anchor.x - (anchor.x - frame.minX) * ratio,
            y: anchor.y - (anchor.y - frame.minY) * ratio,
            width: size.width, height: size.height)
    }

    /// The frame of the pin after `corner` has been dragged to `point`: the corner across stays,
    /// and the larger of the horizontal and the vertical distance to it (the vertical one turned
    /// into a width by the shape of the picture) sets the width, so that a drag along the diagonal
    /// feels right. A pointer on the far side of the corner across gives the smallest size.
    static func frame(
        _ frame: CGRect, imageSize: CGSize, dragging corner: PinGeometry.Corner, to point: CGPoint,
        range: ClosedRange<CGFloat>
    ) -> CGRect {
        let anchor = corner.opposite.point(in: frame)
        let aspect = imageSize.width / max(imageSize.height, 1)
        let horizontal = (point.x - anchor.x) * (corner.isRight ? 1 : -1)
        let vertical = (point.y - anchor.y) * (corner.isTop ? 1 : -1)
        let width = max(horizontal, vertical * aspect, 0)
        let scale = snapped(width / max(imageSize.width, 1), in: range)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: corner.isRight ? anchor.x : anchor.x - size.width,
            y: corner.isTop ? anchor.y : anchor.y - size.height,
            width: size.width, height: size.height)
    }

    /// The frame of the pin at its actual size, about its center, or the nearest the `range`
    /// allows.
    static func actualSize(
        _ frame: CGRect, imageSize: CGSize, range: ClosedRange<CGFloat>
    ) -> CGRect {
        let scale = min(max(1, range.lowerBound), range.upperBound)
        return Self.frame(
            frame, imageSize: imageSize, scaledTo: scale,
            about: CGPoint(x: frame.midX, y: frame.midY))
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
    /// snapped `scale`. The raw scale stays inside the range, so there is nothing to undo when
    /// a gesture goes beyond it.
    static func zoomStep(
        rawScale: CGFloat, factor: CGFloat, in range: ClosedRange<CGFloat>
    ) -> (rawScale: CGFloat, scale: CGFloat) {
        let raw = min(max(rawScale * factor, range.lowerBound), range.upperBound)
        return (raw, snapped(raw, in: range))
    }

    /// The scale in whole percent, as the capsule on the pin shows it.
    static func percent(scale: CGFloat) -> Int {
        Int((scale * 100).rounded())
    }
}
