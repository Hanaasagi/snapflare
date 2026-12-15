import CoreGraphics

/// Where things go while a selection is edited in place (M10.5, F-014, ADR-042): what the mouse
/// is on, relative to the selection, and where the bar of tools goes.
///
/// It is arithmetic on rectangles, so the rules are tested without a window. All rectangles and
/// points are in the points of one display, with the origin at its top left and the y axis
/// pointing down: the points of the screenshot of that display, which is also what the editor's
/// annotations are in. `flipped(_:in:)` turns them into the coordinates of a view.
enum QuickEditGeometry {
    // MARK: What the mouse is on

    /// How near to an edge of the selection the mouse is taken to be on it, in points. A selection
    /// that is a hundred points wide and eight high has handles that cover all of it, and a bar of
    /// four points on each side of every edge keeps it possible to take hold of the long edges.
    static let edgeReach: CGFloat = 4

    /// What a press at a point means for the selection.
    enum Target: Equatable, Sendable {
        /// A handle of the selection, or an edge of it: a drag changes its size.
        case handle(AnnotationHandle)
        /// Inside the selection, where the tool works.
        case inside
        /// Outside the selection, where nothing does.
        case outside
    }

    /// What `point` is on, for `selection`. The eight handles come first, within `handleReach`,
    /// and the nearest one when two are in reach; then the edges, within `edgeReach` along the
    /// whole of the edge; then the inside, which is the part of the selection that is left.
    static func target(at point: CGPoint, of selection: CGRect, handleReach: CGFloat) -> Target {
        if let handle = CropGeometry.handle(at: point, of: selection, radius: handleReach) {
            return .handle(handle)
        }
        if let edge = edge(at: point, of: selection) { return .handle(edge) }
        return selection.contains(point) ? .inside : .outside
    }

    /// The edge of `selection` that `point` is within `edgeReach` of, along its length and a
    /// little beyond: the one that is nearest when two are, and the left or the right one before
    /// the upper or the lower one when they are as near. Nil when the point is on none.
    static func edge(at point: CGPoint, of selection: CGRect) -> AnnotationHandle? {
        let reach = edgeReach
        let alongHeight =
            point.y >= selection.minY - reach && point.y <= selection.maxY + reach
        let alongWidth =
            point.x >= selection.minX - reach && point.x <= selection.maxX + reach
        var nearest: (handle: AnnotationHandle, distance: CGFloat)?
        func consider(_ handle: AnnotationHandle, _ distance: CGFloat) {
            guard distance <= reach else { return }
            if let current = nearest, current.distance <= distance { return }
            nearest = (handle, distance)
        }
        if alongHeight {
            consider(.left, abs(point.x - selection.minX))
            consider(.right, abs(point.x - selection.maxX))
        }
        if alongWidth {
            consider(.top, abs(point.y - selection.minY))
            consider(.bottom, abs(point.y - selection.maxY))
        }
        return nearest?.handle
    }

    /// `point` held inside `selection`, edges included.
    static func clamped(_ point: CGPoint, to selection: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, selection.minX), selection.maxX),
            y: min(max(point.y, selection.minY), selection.maxY))
    }

    // MARK: The bar

    /// How high the bar is, in points: `QuickEditBar.height` is this.
    static let barHeight: CGFloat = 40
    /// How far the bar is from the selection, in points.
    static let barGap: CGFloat = 8
    /// How near to the edge of the part of the display that can be used the bar may come.
    static let barMargin: CGFloat = 8
    /// The room that the size label of the selection takes above it: the label and the gap
    /// between the two. A bar above the selection leaves it free.
    static let labelRoom: CGFloat = 28

    /// Where the bar is, relative to the selection.
    enum BarSide: Equatable, Sendable {
        /// Under the selection, at its right edge: where it goes when there is room.
        case below
        /// Above the selection, above its label.
        case above
        /// Inside the selection near its lower edge, in the middle: a selection that fills the
        /// screen has no room outside it.
        case inside
        /// Where the user put it.
        case moved
    }

    struct BarPlacement: Equatable, Sendable {
        var frame: CGRect
        var side: BarSide
    }

    /// Where the bar of `size` goes for `selection`, in the part `visible` of the display that
    /// is not under the menu bar or the Dock; the bar stays `barMargin` inside it.
    ///
    /// With no place chosen by the user, it is under the selection with its right edge on the
    /// right edge of the selection, `barGap` away (under the label too, when the selection is so
    /// near the top of the display that the label has gone under it); when that does not fit, above the selection,
    /// above the size label; when that does not fit either, inside the selection `barGap` above
    /// its lower edge, in the middle of it. A bar that is wider than what is left to it goes as
    /// far left as it can: its left end is the one that is wanted.
    ///
    /// With `moved`, the place the user dragged the bar to, the bar is there, held inside
    /// `visible`, whatever the selection does.
    static func placeBar(
        size: CGSize, for selection: CGRect, within visible: CGRect, moved: CGPoint? = nil
    ) -> BarPlacement {
        let lowest = visible.maxY - barMargin - size.height
        let highest = visible.minY + barMargin
        func clampedX(_ x: CGFloat) -> CGFloat {
            let low = visible.minX + barMargin
            return max(low, min(x, visible.maxX - barMargin - size.width))
        }
        func clampedY(_ y: CGFloat) -> CGFloat {
            max(highest, min(y, lowest))
        }

        if let moved {
            return BarPlacement(
                frame: CGRect(
                    x: clampedX(moved.x), y: clampedY(moved.y), width: size.width,
                    height: size.height),
                side: .moved)
        }

        let right = selection.maxX - size.width
        // A selection that is at the top of the display has its label under it, where the bar is.
        let labelIsBelow = selection.minY < labelRoom
        let below = selection.maxY + barGap + (labelIsBelow ? labelRoom : 0)
        if below <= lowest {
            return BarPlacement(
                frame: CGRect(
                    x: clampedX(right), y: below, width: size.width, height: size.height),
                side: .below)
        }
        let above = selection.minY - barGap - labelRoom - size.height
        if above >= highest {
            return BarPlacement(
                frame: CGRect(
                    x: clampedX(right), y: above, width: size.width, height: size.height),
                side: .above)
        }
        let inside = selection.maxY - barGap - size.height
        return BarPlacement(
            frame: CGRect(
                x: clampedX(selection.midX - size.width / 2), y: clampedY(inside),
                width: size.width, height: size.height),
            side: .inside)
    }

    // MARK: The card

    /// Where the card of the attributes of the tool that is on goes: one of the two places that
    /// `AttributeLayerGeometry.place` gives for the button of the tool, `below` when it is asked
    /// for the side under the button and `above` when it is asked for the side above it. They are
    /// the same place when only one side has room, or none. `selection` is in the same
    /// coordinates as the two.
    ///
    /// The card is under the bar, as a card is under what it belongs to, as long as there is
    /// room there. It goes above the bar when there is none, which is when the bar is near the
    /// foot of the display, and when under the bar it would cover the selection and above it
    /// would not, so that what is being edited stays in view wherever there is a choice. Nothing
    /// is kept from before: where the bar is now is all that decides, so a bar that is carried
    /// down to the foot of the display has the card above it, and has it under again as soon as
    /// it is carried up.
    static func cardPlacement(
        below: AttributeLayerGeometry.Placement, above: AttributeLayerGeometry.Placement,
        selection: CGRect
    ) -> AttributeLayerGeometry.Placement {
        // With room on one side only, both are the place on that side, and with room on neither
        // both are the place under the button held on the display: the same place, so the card
        // does not move whatever the selection is.
        covers(below.frame, selection) && !covers(above.frame, selection) ? above : below
    }

    /// Whether `frame` is over some of the area of `selection`. Touching an edge of it is not:
    /// what the two share then has no width or no height, which is empty.
    private static func covers(_ frame: CGRect, _ selection: CGRect) -> Bool {
        !frame.intersection(selection).isEmpty
    }

    // MARK: Coordinates

    /// `rect` in a view of `height` points that has its origin at the bottom left, when it is
    /// in the points of the display, which have it at the top left, or the other way round: the
    /// two are the same turn.
    static func flipped(_ rect: CGRect, in height: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    /// `point` flipped the same way.
    static func flipped(_ point: CGPoint, in height: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: height - point.y)
    }
}
