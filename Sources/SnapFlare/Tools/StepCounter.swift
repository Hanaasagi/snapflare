import CoreGraphics

/// The geometry of a step marker (M12.3, F-005): a filled circle with a digit in it, and an
/// optional arrow pointing away from it. Everything is in image points.
///
/// The diameter is `StepSize` (a continuous size in points the user drags on a block slider); the
/// digit is half of it. The arrow is the house `ArrowFigure` at a thin width derived from the
/// diameter, so what is drawn, what the mouse hits and the box it has cannot disagree. Nothing
/// here touches a font or a window: the digit is drawn by `TextLayout`, the arrow by `Renderer`,
/// both from these numbers.
enum StepCounter {
    /// The diameter of a marker of `size`, in image points.
    static func diameter(for size: StepSize) -> CGFloat { size.diameter }

    /// Half the diameter.
    static func radius(for size: StepSize) -> CGFloat { diameter(for: size) / 2 }

    /// The square the circle sits in, centred on `center`.
    static func box(center: CGPoint, size: StepSize) -> CGRect {
        let side = diameter(for: size)
        return CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    /// The width of the arrow's shaft: a tenth of the diameter, but never under 2 points, so a
    /// small marker still has a shaft the mouse can hit.
    static func shaftWidth(diameter: CGFloat) -> CGFloat { max(2, diameter * 0.1) }

    /// The length of the arrow's head at `shaftWidth`: the tapered style's full head (M12.3),
    /// so the threshold below keeps the whole head outside the circle.
    static func headLength(shaftWidth: CGFloat) -> CGFloat {
        max(ArrowFigure.Taper.leastHead, ArrowFigure.Taper.headLengthPerWidth * shaftWidth)
    }

    /// How far the tip has to be from the centre before an arrow is drawn: the radius plus the
    /// head, so the head sits wholly outside the circle. Nearer than this is a plain marker, and
    /// dragging the tip back inside it takes the arrow away.
    static func arrowMinDistance(size: StepSize) -> CGFloat {
        radius(for: size) + headLength(shaftWidth: shaftWidth(diameter: diameter(for: size)))
    }

    /// The font size of the digit: half the diameter.
    static func digitFontSize(diameter: CGFloat) -> CGFloat { diameter * 0.5 }

    /// The most width the digit may take before its font is shrunk to fit: 72% of the diameter,
    /// so a wide number (100 and up) stays inside the circle.
    static func digitMaxWidth(diameter: CGFloat) -> CGFloat { diameter * 0.72 }
}
