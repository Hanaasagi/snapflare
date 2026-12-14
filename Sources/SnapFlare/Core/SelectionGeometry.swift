import CoreGraphics

/// Pure geometry of the selection overlay (F-001, F-002), kept free of AppKit so it can be tested
/// with plain data.
///
/// Unless a function says otherwise, rectangles and points are in AppKit's global coordinates:
/// the origin is the bottom-left corner of the primary display and y grows upward, the space of
/// `NSEvent.mouseLocation` and of `DisplayInfo.frame`.
enum SelectionGeometry {
    /// The shortest side a selection may have, in points, once it is rounded. A drag that ends
    /// with less is taken for a mistouch.
    static let minimumSide: CGFloat = 2

    /// The gap between a selection and the label next to it, and the inset of a label that has to
    /// sit inside the selection.
    static let labelGap: CGFloat = 4

    // MARK: - Top edge

    /// How far down from the top of a display the pointer still counts as being at its top edge,
    /// in points. Over a full-screen app, the system brings the menu bar down when the pointer
    /// rests at the very top. The menu bar is 24 points high, and 33 on the notched display of the
    /// development machine; the band is deeper than both, so it holds the pointer while the bar is
    /// coming down.
    static let topEdgeBand: CGFloat = 40

    /// Whether `point` is within `topEdgeBand` of the top of one of `displays`, the very top and
    /// the sides included.
    static func isAtTopEdge(_ point: CGPoint, of displays: [CGRect]) -> Bool {
        displays.contains { display in
            (display.minX...display.maxX).contains(point.x)
                && (display.maxY - topEdgeBand...display.maxY).contains(point.y)
        }
    }

    // MARK: - Region

    /// The rectangle a drag from `start` to `current` selects on `display`, in any direction.
    ///
    /// Both points are held inside the display, so the selection never leaves the display the
    /// drag started on. Each edge is then rounded to the nearest device pixel, counted from the
    /// origin of the display: the selection drawn is the selection captured, and it comes out the
    /// same on a display whose coordinates are negative.
    static func region(
        from start: CGPoint, to current: CGPoint, in display: CGRect, scale: CGFloat
    ) -> CGRect {
        let a = clamped(start, in: display)
        let b = clamped(current, in: display)
        let minX = snapped(min(a.x, b.x), origin: display.minX, scale: scale)
        let maxX = snapped(max(a.x, b.x), origin: display.minX, scale: scale)
        let minY = snapped(min(a.y, b.y), origin: display.minY, scale: scale)
        let maxY = snapped(max(a.y, b.y), origin: display.minY, scale: scale)
        let left = min(max(minX, display.minX), display.maxX)
        let right = min(max(maxX, display.minX), display.maxX)
        let bottom = min(max(minY, display.minY), display.maxY)
        let top = min(max(maxY, display.minY), display.maxY)
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }

    /// Whether a selection that is already rounded is too small to be one: a click, or a hand that
    /// shook. Exactly `minimumSide` is enough.
    static func isMistouch(_ selection: CGRect) -> Bool {
        selection.width < minimumSide || selection.height < minimumSide
    }

    /// How far the mouse may go from where it was pressed, in points, and the press still be a
    /// click. It is the radius a thumbnail allows before a press is a drag, so that a shake of the
    /// hand is a click in both places.
    static let clickRadius: CGFloat = 4

    /// Whether a press at `start` that is at `point` now is still a click, and not a drag: the
    /// mouse has not gone further than `clickRadius` as the crow flies.
    static func isClick(from start: CGPoint, to point: CGPoint) -> Bool {
        hypot(point.x - start.x, point.y - start.y) <= clickRadius
    }

    /// How far the mouse may go from where it settled, in points, and still be at rest there.
    /// Hands and trackpads shake a little when they are held still. It is the radius that a
    /// click allows, so that a shake is at rest wherever it is a click; for comparison, Windows
    /// lets the mouse stay within a rectangle four pixels wide before it counts a hover.
    static let restRadius: CGFloat = 4

    /// Whether the mouse that is at `point` now still rests where it settled, at `place`: it has
    /// not gone further than `restRadius` as the crow flies.
    static func isAtRest(from place: CGPoint, to point: CGPoint) -> Bool {
        hypot(point.x - place.x, point.y - place.y) <= restRadius
    }

    /// The pixels of `selection` in the frozen image of `display`, which has `scale` pixels per
    /// point. The rectangle is counted from the top left of the image, the way an image is, and
    /// never reaches beyond it.
    static func cropRect(of selection: CGRect, in display: CGRect, scale: CGFloat) -> CGRect {
        let width = (display.width * scale).rounded()
        let height = (display.height * scale).rounded()
        let left = clamp(((selection.minX - display.minX) * scale).rounded(), to: 0...width)
        let right = clamp(((selection.maxX - display.minX) * scale).rounded(), to: 0...width)
        let top = clamp(((display.maxY - selection.maxY) * scale).rounded(), to: 0...height)
        let bottom = clamp(((display.maxY - selection.minY) * scale).rounded(), to: 0...height)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// `selection`, which is in AppKit's global coordinates (the y axis points up), as a rectangle
    /// in the points of `display`: the origin is the top left corner of the display, the y axis
    /// points down, and the points are those of the frozen picture of the display, which is
    /// what the annotations of the editor are in too (M10.5, F-014).
    static func imageRect(of selection: CGRect, in display: CGRect) -> CGRect {
        CGRect(
            x: selection.minX - display.minX, y: display.maxY - selection.maxY,
            width: selection.width, height: selection.height)
    }

    /// The other way: `imageRect`, in the points of `display`, as a rectangle in AppKit's global
    /// coordinates.
    static func globalRect(of imageRect: CGRect, in display: CGRect) -> CGRect {
        CGRect(
            x: display.minX + imageRect.minX, y: display.maxY - imageRect.maxY,
            width: imageRect.width, height: imageRect.height)
    }

    // MARK: - Editing a window

    /// A display as `editingStart` reads it: its ID, where it is, and how many pixels it has to
    /// the point.
    typealias Screen = (id: CGDirectDisplayID, frame: CGRect, scale: CGFloat)

    /// Where the editing in place of a window that was picked begins (F-014, M10.6): the display
    /// that holds most of the window, and the part of the window that is on it, put on the
    /// pixels of that display. A window that reaches beyond a display is cut at its edge. A
    /// window that is on two displays is edited on the one with more of it, and on the first of
    /// them when both have the same. Nil when no display has enough of the window to be a
    /// selection.
    static func editingStart(
        of window: CGRect, on screens: [Screen]
    ) -> (display: CGDirectDisplayID, rect: CGRect)? {
        var best: (screen: Screen, part: CGRect)?
        var bestArea: CGFloat = 0
        for screen in screens {
            let part = window.intersection(screen.frame)
            guard !part.isNull else { continue }
            let area = part.width * part.height
            // Strictly more: of two displays that hold the same part, the first one stays.
            if area > bestArea {
                best = (screen, part)
                bestArea = area
            }
        }
        guard let best else { return nil }
        let rect = region(
            from: CGPoint(x: best.part.minX, y: best.part.minY),
            to: CGPoint(x: best.part.maxX, y: best.part.maxY),
            in: best.screen.frame, scale: best.screen.scale)
        return isMistouch(rect) ? nil : (best.screen.id, rect)
    }

    /// Whether `a` and `b` are the same selection: no edge is further from the other's than the
    /// rounding that putting a selection on the pixels and back can add. A selection that the user
    /// moved away and put back is the same as before.
    static func isSameSelection(_ a: CGRect, _ b: CGRect) -> Bool {
        let tolerance: CGFloat = 0.01
        return abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance
            && abs(a.maxX - b.maxX) < tolerance && abs(a.maxY - b.maxY) < tolerance
    }

    // MARK: - Dimming

    /// The rectangles that are dimmed: `bounds` without `hole`, as up to four strips that touch
    /// but never overlap. Without a hole, or with one that has no area inside `bounds`, the whole
    /// of `bounds`.
    static func dimRects(in bounds: CGRect, excluding hole: CGRect?) -> [CGRect] {
        guard let hole = hole?.intersection(bounds), !hole.isNull, hole.width > 0, hole.height > 0
        else { return [bounds] }
        let strips = [
            CGRect(
                x: bounds.minX, y: bounds.minY, width: bounds.width,
                height: hole.minY - bounds.minY),
            CGRect(
                x: bounds.minX, y: hole.maxY, width: bounds.width,
                height: bounds.maxY - hole.maxY),
            CGRect(
                x: bounds.minX, y: hole.minY, width: hole.minX - bounds.minX,
                height: hole.height),
            CGRect(
                x: hole.maxX, y: hole.minY, width: bounds.maxX - hole.maxX, height: hole.height),
        ]
        return strips.filter { $0.width > 0 && $0.height > 0 }
    }

    // MARK: - Labels

    /// Where the size label of a region goes: above the selection with its left edge on the left
    /// edge of the selection; below it when there is no room above; inside, at the top left, when
    /// there is no room below either. It never leaves the display on the left or the right, and a
    /// selection narrower than the label does not limit it.
    static func labelFrame(for selection: CGRect, labelSize: CGSize, in display: CGRect) -> CGRect {
        var origin = CGPoint(x: selection.minX, y: selection.maxY + labelGap)
        if origin.y + labelSize.height > display.maxY {
            origin.y = selection.minY - labelGap - labelSize.height
            if origin.y < display.minY {
                origin = CGPoint(
                    x: selection.minX + labelGap,
                    y: selection.maxY - labelGap - labelSize.height)
            }
        }
        origin.x = clamp(
            origin.x, to: display.minX...max(display.minX, display.maxX - labelSize.width))
        return CGRect(origin: origin, size: labelSize)
    }

    /// Where the label of a highlighted window goes: in the middle of the part of the window that
    /// can be seen on the display, moved only as far as it takes to stay inside the display. A
    /// window smaller than its label gets a label that is wider than it.
    static func centeredLabelFrame(
        in visible: CGRect, labelSize: CGSize, display: CGRect
    ) -> CGRect {
        let x = clamp(
            visible.midX - labelSize.width / 2,
            to: display.minX...max(display.minX, display.maxX - labelSize.width))
        let y = clamp(
            visible.midY - labelSize.height / 2,
            to: display.minY...max(display.minY, display.maxY - labelSize.height))
        return CGRect(origin: CGPoint(x: x, y: y), size: labelSize)
    }

    // MARK: - Hint

    /// The room between the top edge of a display and the hint of a scrolling capture, which
    /// keeps it clear of the menu bar and the notch.
    static let hintTopInset: CGFloat = 64

    /// Where the hint goes: in the middle of the display from side to side, `hintTopInset` below
    /// its top edge, on whole points. A hint wider than the display keeps to its left edge, and
    /// on a display too low for the inset it rests on the bottom edge.
    static func hintFrame(size: CGSize, in display: CGRect) -> CGRect {
        let x = display.minX + max(0, (display.width - size.width) / 2).rounded()
        let y = max(display.minY, display.maxY - hintTopInset - size.height)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    // MARK: - Helpers

    private static func clamped(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: clamp(point.x, to: rect.minX...rect.maxX),
            y: clamp(point.y, to: rect.minY...rect.maxY))
    }

    private static func clamp(_ value: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// `value` rounded to the nearest whole pixel counted from `origin`; a half goes up.
    private static func snapped(_ value: CGFloat, origin: CGFloat, scale: CGFloat) -> CGFloat {
        origin + ((value - origin) * scale).rounded() / scale
    }
}
