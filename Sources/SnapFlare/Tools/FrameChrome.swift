import CoreGraphics

/// The marks round a region and the places the mouse takes hold of them (M10.7, the frame
/// family): an L shaped bracket on each corner and a short bar on the middle of each edge. The
/// region of a capture, the region of the quick edit and the choice of a crop all have them.
///
/// The marks are outside the region, with their inner edge on its edge, so that they never cover
/// what is chosen; where the region touches the edge of what can be seen (`limits`) a mark that
/// would be cut off is drawn inside it instead, a side at a time. It is geometry and nothing
/// else; `ChromePainter` draws it. The lengths are points of the screen, multiplied by `unit`,
/// the size of a screen point in the units of the region.
struct FrameChrome: Equatable, Sendable {
    /// The L of a corner, as the six points of its outline.
    struct Bracket: Equatable, Sendable {
        let handle: AnnotationHandle
        let outline: [CGPoint]
    }

    /// The bar of an edge.
    struct Bar: Equatable, Sendable {
        let handle: AnnotationHandle
        let rect: CGRect

        /// The four corners of the bar, going round from the top left.
        var outline: [CGPoint] {
            [
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
            ]
        }
    }

    let region: CGRect
    let unit: CGFloat
    /// The four brackets, from the top left going round.
    let brackets: [Bracket]
    /// The four bars, top, right, bottom and left; none when the region is too small.
    let bars: [Bar]

    /// - Parameters:
    ///   - limits: The part of the plane the marks can be seen in, such as the screen; nil when
    ///     there is no such edge. A mark that would go past it is drawn inside the region.
    ///   - active: The mark the mouse is on or presses, which is drawn thicker.
    ///   - boost: How much thicker every mark is, in points of the screen: 1 with Increase
    ///     Contrast on.
    init(
        region: CGRect, unit: CGFloat, limits: CGRect? = nil, active: AnnotationHandle? = nil,
        boost: CGFloat = 0
    ) {
        self.region = region
        self.unit = unit

        let rest = (SelectionChrome.markThickness + boost) * unit
        func thickness(_ handle: AnnotationHandle) -> CGFloat {
            let base =
                handle == active
                ? SelectionChrome.activeMarkThickness : SelectionChrome.markThickness
            return (base + boost) * unit
        }
        // Whether a mark of the usual thickness fits outside each side, which decides where the
        // marks of that side go; the thicker one of the mouse does not move them.
        let left = limits.map { region.minX - rest >= $0.minX } ?? true
        let right = limits.map { region.maxX + rest <= $0.maxX } ?? true
        let top = limits.map { region.minY - rest >= $0.minY } ?? true
        let bottom = limits.map { region.maxY + rest <= $0.maxY } ?? true

        let shortSide = min(region.width, region.height) / unit
        let arm =
            max(
                min(SelectionChrome.bracketArm, shortSide / 3),
                SelectionChrome.markThickness + boost) * unit

        func bracket(
            _ handle: AnnotationHandle, at corner: CGPoint, towardsX ex: CGFloat,
            towardsY ey: CGFloat, outsideX: Bool, outsideY: Bool
        ) -> Bracket {
            let t = thickness(handle)
            let x0 = outsideX ? corner.x - ex * t : corner.x
            let y0 = outsideY ? corner.y - ey * t : corner.y
            return Bracket(
                handle: handle,
                outline: [
                    CGPoint(x: x0, y: y0),
                    CGPoint(x: corner.x + ex * arm, y: y0),
                    CGPoint(x: corner.x + ex * arm, y: y0 + ey * t),
                    CGPoint(x: x0 + ex * t, y: y0 + ey * t),
                    CGPoint(x: x0 + ex * t, y: corner.y + ey * arm),
                    CGPoint(x: x0, y: corner.y + ey * arm),
                ])
        }
        brackets = [
            bracket(
                .topLeft, at: CGPoint(x: region.minX, y: region.minY), towardsX: 1, towardsY: 1,
                outsideX: left, outsideY: top),
            bracket(
                .topRight, at: CGPoint(x: region.maxX, y: region.minY), towardsX: -1, towardsY: 1,
                outsideX: right, outsideY: top),
            bracket(
                .bottomRight, at: CGPoint(x: region.maxX, y: region.maxY), towardsX: -1,
                towardsY: -1, outsideX: right, outsideY: bottom),
            bracket(
                .bottomLeft, at: CGPoint(x: region.minX, y: region.maxY), towardsX: 1,
                towardsY: -1, outsideX: left, outsideY: bottom),
        ]

        guard shortSide >= SelectionChrome.minimumSideForBars else {
            bars = []
            return
        }
        let length = SelectionChrome.barLength * unit
        let topThickness = thickness(.top)
        let rightThickness = thickness(.right)
        let bottomThickness = thickness(.bottom)
        let leftThickness = thickness(.left)
        bars = [
            Bar(
                handle: .top,
                rect: CGRect(
                    x: region.midX - length / 2, y: top ? region.minY - topThickness : region.minY,
                    width: length, height: topThickness)),
            Bar(
                handle: .right,
                rect: CGRect(
                    x: right ? region.maxX : region.maxX - rightThickness,
                    y: region.midY - length / 2, width: rightThickness, height: length)),
            Bar(
                handle: .bottom,
                rect: CGRect(
                    x: region.midX - length / 2,
                    y: bottom ? region.maxY : region.maxY - bottomThickness, width: length,
                    height: bottomThickness)),
            Bar(
                handle: .left,
                rect: CGRect(
                    x: left ? region.minX - leftThickness : region.minX,
                    y: region.midY - length / 2, width: leftThickness, height: length)),
        ]
    }

    /// Whether a mark with this `outline` is outside the region, as the marks are when there is
    /// room: not one of its points is inside it. The dark line round such a mark stays outside
    /// the region as well, and a mark that has been put inside it, at the edge of what can be
    /// seen, keeps its line whole.
    func isOutside(_ outline: [CGPoint]) -> Bool {
        let inner = region.insetBy(dx: unit / 100, dy: unit / 100)
        return !outline.contains { inner.contains($0) }
    }

    // MARK: Taking hold

    /// The corner or the edge a press at `point` takes: a corner first, when the point is in the
    /// square of one, and else an edge, when it is in its band. Nil for everywhere else, which
    /// is the inside of the region, to a press that is for the region itself.
    func grab(at point: CGPoint) -> AnnotationHandle? {
        let shortSide = min(region.width, region.height) / unit
        // A small region has smaller places, so that the four corners and the four edges do not
        // cover it: the corner square is a third of the short side when that is less than 24.
        let scale =
            min(SelectionChrome.cornerZoneSide, shortSide / 3) / SelectionChrome.cornerZoneSide
        let inside = SelectionChrome.cornerZoneSide / 3 * scale * unit
        let outside = SelectionChrome.cornerZoneSide * 2 / 3 * scale * unit

        let corners: [(AnnotationHandle, CGPoint, CGFloat, CGFloat)] = [
            (.topLeft, CGPoint(x: region.minX, y: region.minY), 1, 1),
            (.topRight, CGPoint(x: region.maxX, y: region.minY), -1, 1),
            (.bottomRight, CGPoint(x: region.maxX, y: region.maxY), -1, -1),
            (.bottomLeft, CGPoint(x: region.minX, y: region.maxY), 1, -1),
        ]
        for (handle, corner, ex, ey) in corners {
            // `ex` and `ey` point into the region.
            let x =
                ex > 0
                ? corner.x - outside...corner.x + inside : corner.x - inside...corner.x + outside
            let y =
                ey > 0
                ? corner.y - outside...corner.y + inside : corner.y - inside...corner.y + outside
            if x.contains(point.x), y.contains(point.y) { return handle }
        }

        let bandOutside = SelectionChrome.edgeBandOutside * scale * unit
        let bandInside = SelectionChrome.edgeBandInside * scale * unit
        if (region.minX...region.maxX).contains(point.x) {
            if (region.minY - bandOutside...region.minY + bandInside).contains(point.y) {
                return .top
            }
            if (region.maxY - bandInside...region.maxY + bandOutside).contains(point.y) {
                return .bottom
            }
        }
        if (region.minY...region.maxY).contains(point.y) {
            if (region.minX - bandOutside...region.minX + bandInside).contains(point.x) {
                return .left
            }
            if (region.maxX - bandInside...region.maxX + bandOutside).contains(point.x) {
                return .right
            }
        }
        return nil
    }
}
