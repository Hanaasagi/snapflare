import CoreGraphics

/// The selection of an annotation as the object family draws it and as the mouse takes hold of it
/// (M10.7): where the frame is, where the handles and the thin line are, and what a press at a
/// point takes.
///
/// It is geometry and nothing else. The coordinates are those of the annotation, image points;
/// the lengths are points of the screen (`SelectionChrome`), so they are multiplied by `unit`, the
/// size of a screen point in image points, which is 1 at 100% and 0.5 at 200%. What draws the
/// colors and the rings is `ChromePainter`.
struct ObjectChrome: Equatable, Sendable {
    /// A round handle: where it is, how wide it is drawn, and half the side of the square it is
    /// taken in.
    struct Handle: Equatable, Sendable {
        let handle: AnnotationHandle
        let center: CGPoint
        let diameter: CGFloat
        let reach: CGFloat
    }

    /// The strip an edge of a shape is taken in.
    struct Edge: Equatable, Sendable {
        let handle: AnnotationHandle
        let band: CGRect
    }

    /// The guide line of a bent arrow (M11.11): from the middle of the chord to the middle handle,
    /// which is off the curve. Dashed, so it reads as a helper and not as part of the arrow.
    struct Tether: Equatable, Sendable {
        let from: CGPoint
        let to: CGPoint
    }

    /// What a press takes: a handle, which can be a corner, an end or the size of a text, or an
    /// edge, which only a shape has.
    enum Grab: Equatable, Sendable {
        case handle(AnnotationHandle)
        case edge(AnnotationHandle)
    }

    /// The frame round a shape or a text; nil for a line and a stroke, which have no frame.
    let frame: CGRect?
    /// The thin line: from end to end for a line, along the path for a stroke; empty for the
    /// others. A line shorter than it takes to hold its ends is drawn longer, as its handles are.
    let path: [CGPoint]
    /// The round handles, the one that wins when two are as near first.
    let handles: [Handle]
    /// The strips of the edges that are long enough to be taken.
    let edges: [Edge]
    /// The dashed guide line of a bent arrow; nil for everything else, and for an arrow that is
    /// straight or too short to have a middle handle.
    let tether: Tether?

    init(
        of annotation: Annotation, unit: CGFloat, typing: Bool = false, visible: CGRect = .infinite,
        pointing: Bool = false
    ) {
        switch annotation.kind {
        case .arrow, .line:
            self = Self.line(annotation, unit: unit)
        case .pen, .highlight, .mosaic:
            self = ObjectChrome(frame: nil, path: annotation.points, handles: [], edges: [])
        case .text, .rectangle, .ellipse, .region, .spotlight:
            self = Self.framed(
                annotation, unit: unit, typing: typing, visible: visible, pointing: pointing)
        case .step:
            self = Self.step(annotation, unit: unit)
        }
    }

    private init(
        frame: CGRect?, path: [CGPoint], handles: [Handle], edges: [Edge], tether: Tether? = nil
    ) {
        self.frame = frame
        self.path = path
        self.handles = handles
        self.edges = edges
        self.tether = tether
    }

    // MARK: Taking hold

    /// What a press at `point` takes: the handle whose square it is in, the nearest one when
    /// there are several; failing that, the edge whose strip it is in. Nothing when it is
    /// neither, which is for the shape itself, or what is under it, to answer.
    func grab(at point: CGPoint) -> Grab? {
        var nearest: (handle: Handle, distance: CGFloat)?
        for handle in handles {
            let dx = abs(point.x - handle.center.x)
            let dy = abs(point.y - handle.center.y)
            guard dx <= handle.reach, dy <= handle.reach else { continue }
            let distance = hypot(dx, dy)
            if let current = nearest, current.distance <= distance { continue }
            nearest = (handle, distance)
        }
        if let nearest { return .handle(nearest.handle.handle) }
        for edge in edges where Self.contains(edge.band, point) {
            return .edge(edge.handle)
        }
        return nil
    }

    /// The edges of the rectangle count: a press on the line of a strip is on it.
    private static func contains(_ rect: CGRect, _ point: CGPoint) -> Bool {
        point.x >= rect.minX && point.x <= rect.maxX && point.y >= rect.minY
            && point.y <= rect.maxY
    }

    // MARK: Building

    private static func line(_ annotation: Annotation, unit: CGFloat) -> ObjectChrome {
        var tail = annotation.start
        var tip = annotation.end
        let span = hypot(tip.x - tail.x, tip.y - tail.y)
        let least = SelectionChrome.minimumLineSpan * unit
        // A bent arrow is drawn along its curve, and its ends are where they are: the curve is not
        // a thread however near its ends are, so nothing is stretched (M11.11).
        if let curve = annotation.curve {
            return bent(curve, unit: unit)
        }
        if span < least {
            // Along the line, from its middle; a line of no length has no direction, and goes
            // along the x axis.
            let middle = CGPoint(x: (tail.x + tip.x) / 2, y: (tail.y + tip.y) / 2)
            let dx = span > 0 ? (tip.x - tail.x) / span : 1
            let dy = span > 0 ? (tip.y - tail.y) / span : 0
            tail = CGPoint(x: middle.x - dx * least / 2, y: middle.y - dy * least / 2)
            tip = CGPoint(x: middle.x + dx * least / 2, y: middle.y + dy * least / 2)
        }
        let diameter = SelectionChrome.lineEndDiameter * unit
        let reach = SelectionChrome.lineEndReach * unit
        var handles = [
            Handle(handle: .end, center: tip, diameter: diameter, reach: reach),
            Handle(handle: .start, center: tail, diameter: diameter, reach: reach),
        ]
        // Only an arrow bends, and while it is straight its middle handle is on the line, between
        // the two ends: too short a line and the three squares would crowd. A bent arrow has its
        // handle off the line, so it keeps it however short the chord is.
        if annotation.kind == .arrow, span >= SelectionChrome.minimumSpanForBend * unit {
            let middle = CGPoint(x: (tail.x + tip.x) / 2, y: (tail.y + tip.y) / 2)
            handles.append(
                Handle(handle: .bend, center: middle, diameter: diameter, reach: reach))
        }
        return ObjectChrome(frame: nil, path: [tail, tip], handles: handles, edges: [])
    }

    /// A bent arrow: the thin line along the curve, the two ends, the middle handle on the control
    /// point, and the dashed guide from the middle of the chord to it (M11.11).
    ///
    /// The middle handle is always there: it is off the line, so it does not crowd the ends however
    /// short the chord is — dragging an end in towards the other must not take the handle and the
    /// guide away (L4, 2026-12-29). Where it lands on an end, the end is taken first.
    private static func bent(_ curve: ArrowCurve, unit: CGFloat) -> ObjectChrome {
        let diameter = SelectionChrome.lineEndDiameter * unit
        let reach = SelectionChrome.lineEndReach * unit
        let handles = [
            Handle(handle: .end, center: curve.end, diameter: diameter, reach: reach),
            Handle(handle: .start, center: curve.start, diameter: diameter, reach: reach),
            Handle(handle: .bend, center: curve.control, diameter: diameter, reach: reach),
        ]
        return ObjectChrome(
            frame: nil,
            path: curve.flattened(tolerance: SelectionChrome.hairlineCurveTolerance * unit),
            handles: handles, edges: [],
            tether: Tether(from: curve.chordMiddle, to: curve.control))
    }

    /// A step marker (M12.3): a tight frame round the circle, with **no size handle** — the width
    /// is set on the card, as a line's is. With an arrow it adds the tip handle and the bend handle
    /// of the arrow family (M11.11) and the dashed tether when bent; the hairline is left out so
    /// nothing is drawn across the circle. The body carries the marker.
    private static func step(_ annotation: Annotation, unit: CGFloat) -> ObjectChrome {
        let badge = StepCounter.box(center: annotation.start, size: annotation.style.stepSize)
        let gap = SelectionChrome.tightFrameGap * unit
        var frame = badge.insetBy(dx: -gap, dy: -gap)
        let least = SelectionChrome.minimumFrameSide * unit
        if frame.width < least {
            frame = CGRect(
                x: frame.midX - least / 2, y: frame.minY, width: least, height: frame.height)
        }
        if frame.height < least {
            frame = CGRect(
                x: frame.minX, y: frame.midY - least / 2, width: frame.width, height: least)
        }
        let diameter = SelectionChrome.lineEndDiameter * unit
        let reach = SelectionChrome.lineEndReach * unit
        func handle(_ handle: AnnotationHandle, at center: CGPoint) -> Handle {
            Handle(handle: handle, center: center, diameter: diameter, reach: reach)
        }
        // No arrow: the tip handle rests above the circle, ready to be dragged out into an arrow
        // in any direction (M12.3). The body still carries the marker.
        guard annotation.start != annotation.end else {
            let rest = CGPoint(
                x: badge.midX, y: badge.minY - SelectionChrome.stepTipRestOffset * unit)
            return ObjectChrome(
                frame: frame, path: [], handles: [handle(.end, at: rest)], edges: [])
        }
        if let curve = annotation.curve {
            return ObjectChrome(
                frame: frame, path: [],
                handles: [handle(.end, at: curve.end), handle(.bend, at: curve.control)],
                edges: [], tether: Tether(from: curve.chordMiddle, to: curve.control))
        }
        let tip = annotation.end
        var handles = [handle(.end, at: tip)]
        let span = hypot(tip.x - annotation.start.x, tip.y - annotation.start.y)
        if span >= SelectionChrome.minimumSpanForBend * unit {
            let middle = CGPoint(
                x: (annotation.start.x + tip.x) / 2, y: (annotation.start.y + tip.y) / 2)
            handles.append(handle(.bend, at: middle))
        }
        return ObjectChrome(frame: frame, path: [], handles: handles, edges: [])
    }

    /// A shape and a text: the frame, the corners and the strips.
    private static func framed(
        _ annotation: Annotation, unit: CGFloat, typing: Bool, visible: CGRect, pointing: Bool
    ) -> ObjectChrome {
        let painted = annotation.kind == .text ? annotation.box : annotation.paintedBounds
        let tight = annotation.kind == .spotlight || annotation.kind == .text
        let gap = (tight ? SelectionChrome.tightFrameGap : SelectionChrome.frameGap) * unit
        var frame = painted.insetBy(dx: -gap, dy: -gap)
        let least = SelectionChrome.minimumFrameSide * unit
        if frame.width < least {
            frame = CGRect(
                x: frame.midX - least / 2, y: frame.minY, width: least, height: frame.height)
        }
        if frame.height < least {
            frame = CGRect(
                x: frame.minX, y: frame.midY - least / 2, width: frame.width, height: least)
        }

        let diameter = SelectionChrome.cornerHandleDiameter * unit
        let reach = SelectionChrome.cornerHandleReach * unit
        func handle(_ handle: AnnotationHandle, at center: CGPoint) -> Handle {
            Handle(handle: handle, center: center, diameter: diameter, reach: reach)
        }
        let bottomRight = CGPoint(x: frame.maxX, y: frame.maxY)
        if annotation.kind == .text {
            var handles: [Handle] = []
            if annotation.style.textBackground == .callout, let target = annotation.callout {
                let tip = target.point
                let reach = SelectionChrome.lineEndReach * unit
                var center = tip
                // A covered or clipped target is still editable. A proxy is never stored as
                // the target. Leave enough room for the size handle at small zooms.
                if !pointing,
                    annotation.calloutGeometry == nil
                        || !visible.insetBy(dx: -unit, dy: -unit).contains(tip)
                        || Plane.distance(from: tip, to: bottomRight) < 2 * reach
                {
                    let gap = reach * 1.4
                    // A long line can extend far beyond the crop. Centre the proxy on the
                    // part the user sees, keeping it outside the actual text when possible.
                    let clipped = frame.intersection(visible)
                    let segment = clipped.isNull ? frame : clipped
                    let options = [
                        CGPoint(x: segment.midX, y: frame.minY - gap),
                        CGPoint(x: frame.minX - gap, y: segment.midY),
                        CGPoint(x: segment.midX, y: frame.maxY + gap),
                        CGPoint(x: frame.maxX + gap, y: segment.midY),
                    ]
                    center =
                        options.filter { visible.contains($0) }.min {
                            Plane.distance(from: $0, to: tip) < Plane.distance(from: $1, to: tip)
                        } ?? AnnotationCreation.clamped(tip, to: visible)
                }
                handles.append(
                    Handle(
                        handle: .calloutTip, center: center,
                        diameter: SelectionChrome.lineEndDiameter * unit, reach: reach))
            }
            if !typing { handles.append(handle(.textSize, at: bottomRight)) }
            return ObjectChrome(frame: typing ? nil : frame, path: [], handles: handles, edges: [])
        }

        let handles = [
            handle(.topLeft, at: CGPoint(x: frame.minX, y: frame.minY)),
            handle(.topRight, at: CGPoint(x: frame.maxX, y: frame.minY)),
            handle(.bottomRight, at: bottomRight),
            handle(.bottomLeft, at: CGPoint(x: frame.minX, y: frame.maxY)),
        ]

        // Each strip reaches from what is painted, outwards, to a little beyond the frame.
        let beyond = SelectionChrome.edgeStripBeyondFrame * unit
        let longest = SelectionChrome.minimumEdgeLength * unit
        var edges: [Edge] = []
        if frame.width >= longest {
            edges.append(
                Edge(
                    handle: .top,
                    band: CGRect(
                        x: frame.minX, y: frame.minY - beyond, width: frame.width,
                        height: painted.minY - (frame.minY - beyond))))
        }
        if frame.height >= longest {
            edges.append(
                Edge(
                    handle: .right,
                    band: CGRect(
                        x: painted.maxX, y: frame.minY,
                        width: frame.maxX + beyond - painted.maxX, height: frame.height)))
        }
        if frame.width >= longest {
            edges.append(
                Edge(
                    handle: .bottom,
                    band: CGRect(
                        x: frame.minX, y: painted.maxY, width: frame.width,
                        height: frame.maxY + beyond - painted.maxY)))
        }
        if frame.height >= longest {
            edges.append(
                Edge(
                    handle: .left,
                    band: CGRect(
                        x: frame.minX - beyond, y: frame.minY,
                        width: painted.minX - (frame.minX - beyond), height: frame.height)))
        }
        return ObjectChrome(frame: frame, path: [], handles: handles, edges: edges)
    }
}
