import CoreGraphics

/// Moving an annotation and changing its shape with a handle (F-005). Both give a new annotation
/// from the one the drag started with, so the same call serves every step of the drag, and
/// cancelling it is putting the original back.
extension Annotation {
    /// The annotation moved by `delta`, but not out of `bounds`: it stops at the edge of the
    /// image. A text is different: only its top left corner is kept in the image, so the box may
    /// hang past the right and the bottom — what you see while typing is what stays, and copy or
    /// save cuts what is outside the picture.
    func moved(by delta: CGSize, within bounds: CGRect, previousSide: CalloutTarget.Side? = nil)
        -> Annotation
    {
        let dx: CGFloat
        let dy: CGFloat
        if kind == .text {
            dx = Self.shiftCorner(delta.width, of: start.x, within: bounds.minX...bounds.maxX)
            dy = Self.shiftCorner(delta.height, of: start.y, within: bounds.minY...bounds.maxY)
        } else {
            let box = box
            dx = Self.shift(delta.width, box.minX...box.maxX, within: bounds.minX...bounds.maxX)
            dy = Self.shift(delta.height, box.minY...box.maxY, within: bounds.minY...bounds.maxY)
        }
        var moved = self
        moved.start = CGPoint(x: start.x + dx, y: start.y + dy)
        moved.end = CGPoint(x: end.x + dx, y: end.y + dy)
        moved.points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
        moved.bend = bend.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
        // A region that did not go anywhere is still the automatic mosaic's.
        if dx != 0 || dy != 0 {
            moved.isAuto = false
            if let target = callout, style.textBackground == .callout {
                moved.connectCallout(to: target.point, previous: previousSide ?? target.side)
            }
        }
        return moved
    }

    /// The annotation put inside `bounds` if it is not, and as it is if it is. A text only moves
    /// when its top left corner is outside; hanging past the right or the bottom is left alone.
    func kept(within bounds: CGRect) -> Annotation {
        moved(by: .zero, within: bounds)
    }

    /// How far to move along one axis: `delta`, but not so far that `box` leaves `bounds`. A box
    /// longer than `bounds` is put at its start.
    private static func shift(
        _ delta: CGFloat, _ box: ClosedRange<CGFloat>, within bounds: ClosedRange<CGFloat>
    ) -> CGFloat {
        let toStart = bounds.lowerBound - box.lowerBound
        let toEnd = bounds.upperBound - box.upperBound
        if toStart > toEnd { return toStart }
        return min(max(delta, toStart), toEnd)
    }

    /// How far to move a text's top left corner: `delta`, but not out of `bounds`.
    private static func shiftCorner(
        _ delta: CGFloat, of corner: CGFloat, within bounds: ClosedRange<CGFloat>
    ) -> CGFloat {
        min(max(delta, bounds.lowerBound - corner), bounds.upperBound - corner)
    }

    /// The annotation with the part of it that `handle` stands for moved to `point`, inside
    /// `bounds`.
    ///
    /// A corner moves two edges of a rectangle, an ellipse or a spotlight and a middle moves one.
    /// Taken past the opposite edge, the shape turns over, so there is no "wrong side". An arrow
    /// or a line is no shorter than a drag has to be to make one. A stroke has no handles and
    /// stays as it is, and so does a text: its size is the size of its words.
    ///
    /// - Parameters:
    ///   - proportional: ⇧ is held: a shape keeps its width to height ratio, an arrow or a line
    ///     goes along a multiple of 45°.
    ///   - fromCenter: ⌥ is held: the middle stays, and the other side or end goes the opposite
    ///     way.
    ///   - unit: The size of a point of the screen in image points, 1 / zoom. Only the middle
    ///     handle of an arrow uses it: letting go near the line makes it straight again, and that
    ///     nearness is felt on the screen (M11.11).
    func resized(
        _ handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect,
        proportional: Bool = false, fromCenter: Bool = false, unit: CGFloat = 1
    ) -> Annotation {
        switch kind {
        case .arrow, .line:
            return resizedArrow(
                handle, to: point, within: bounds, proportional: proportional,
                fromCenter: fromCenter, unit: unit)
        case .rectangle, .ellipse, .region, .spotlight:
            return resizedBox(
                handle, to: point, within: bounds, proportional: proportional,
                fromCenter: fromCenter)
        case .step:
            return resizedStep(
                handle, to: point, within: bounds, proportional: proportional, unit: unit)
        case .pen, .highlight, .mosaic, .text:
            return self
        }
    }

    /// A step marker (M12.3): the tip handle moves the arrow's tip — dragging it back inside the
    /// circle takes the arrow away — and the bend handle bends it as an arrow's does (M11.11). The
    /// circle has no size handle; its width is set on the card, as a line's is.
    private func resizedStep(
        _ handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect,
        proportional: Bool, unit: CGFloat
    ) -> Annotation {
        switch handle {
        case .bend:
            var bent = self
            bent.bend = ArrowBending.control(
                from: start, to: end, handleAt: point, symmetric: proportional, unit: unit)
            return bent
        case .end:
            var target = AnnotationCreation.clamped(point, to: bounds)
            if proportional,
                let ends = LineResizing.resized(
                    start: start, end: end, handle: .end, to: point, within: bounds,
                    snapped: true, fromCenter: false)
            {
                target = ends.end
            }
            var changed = self
            if hypot(target.x - start.x, target.y - start.y)
                < StepCounter.arrowMinDistance(size: style.stepSize)
            {
                changed.end = start
                changed.bend = nil
            } else {
                changed.end = target
            }
            return changed
        default:
            return self
        }
    }

    private func resizedArrow(
        _ handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect, proportional: Bool,
        fromCenter: Bool, unit: CGFloat
    ) -> Annotation {
        // The middle handle bends the arrow; only an arrow has one (M11.11).
        if handle == .bend {
            guard kind == .arrow else { return self }
            var bent = self
            bent.bend = ArrowBending.control(
                from: start, to: end, handleAt: point, symmetric: proportional, unit: unit)
            return bent
        }
        guard handle == .start || handle == .end else { return self }
        if proportional || fromCenter {
            guard
                let ends = LineResizing.resized(
                    start: start, end: end, handle: handle, to: point, within: bounds,
                    snapped: proportional, fromCenter: fromCenter)
            else { return self }
            var resized = self
            resized.start = ends.start
            resized.end = ends.end
            return withBendKept(resized)
        }
        let fixed = handle == .start ? end : start
        let loose = handle == .start ? start : end

        var target = AnnotationCreation.clamped(point, to: bounds)
        var dx = target.x - fixed.x
        var dy = target.y - fixed.y
        let length = hypot(dx, dy)
        if length < AnnotationCreation.minimumDrag {
            // The shortest arrow, towards the mouse; right on the other end, the way it went.
            if length > 0 {
                dx /= length
                dy /= length
            } else {
                let original = hypot(loose.x - fixed.x, loose.y - fixed.y)
                dx = (loose.x - fixed.x) / original
                dy = (loose.y - fixed.y) / original
            }
            target = CGPoint(
                x: fixed.x + dx * AnnotationCreation.minimumDrag,
                y: fixed.y + dy * AnnotationCreation.minimumDrag)
            // At the edge of the image there may be no room for it.
            guard bounds.contains(target) else { return self }
        }

        var resized = self
        if handle == .start {
            resized.start = target
        } else {
            resized.end = target
        }
        return withBendKept(resized)
    }

    /// The arrow with its control point left where it was (M11.11): **dragging an end changes the
    /// arc**, because the curve is worked out from the new ends and the same control point. Pulling
    /// an end towards the control point flattens the arc, pulling it away deepens it, and taking it
    /// past the control point makes a hook — the head always points the way the curve arrives.
    /// A line keeps no control point at all.
    private func withBendKept(_ resized: Annotation) -> Annotation {
        guard kind != .arrow else { return resized }
        var straight = resized
        straight.bend = nil
        return straight
    }

    private func resizedBox(
        _ handle: AnnotationHandle, to point: CGPoint, within bounds: CGRect, proportional: Bool,
        fromCenter: Bool
    ) -> Annotation {
        // `.start` and `.end` are the handles of an arrow, and `.textSize` the one of a text.
        guard handle != .start, handle != .end, handle != .textSize, handle != .calloutTip else {
            return self
        }
        let box = box
        var resized = self
        if proportional || fromCenter {
            let keys = BoxResizing.resized(
                box, by: handle, to: point, within: bounds, proportional: proportional,
                fromCenter: fromCenter)
            resized.start = CGPoint(x: keys.minX, y: keys.minY)
            resized.end = CGPoint(x: keys.maxX, y: keys.maxY)
        } else {
            let corners = AnnotationSpan.resized(box, by: handle, to: point, within: bounds)
            resized.start = corners.topLeft
            resized.end = corners.bottomRight
        }
        // A handle dragged to where it already is leaves a region the automatic mosaic's.
        if resized.box != box { resized.isAuto = false }
        return resized
    }
}
