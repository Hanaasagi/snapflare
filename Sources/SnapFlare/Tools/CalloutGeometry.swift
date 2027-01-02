import CoreGraphics

/// A tail joins the straight portion of a rounded text box. Points are in image space.
struct CalloutGeometry {
    typealias Side = CalloutTarget.Side
    let box: CGRect
    let radius: CGFloat
    let side: Side
    let triangle: [CGPoint]

    /// Try a slanted tail below the words, then the other sides. In a tight crop use the
    /// available space. Only a newly made callout gets this automatic placement.
    static func initialTip(for box: CGRect, within bounds: CGRect) -> CGPoint {
        let left = box.midX - min(box.width * 0.25, 18)
        let candidates = [
            CGPoint(x: left, y: box.maxY + 26),
            CGPoint(x: left, y: box.minY - 26),
            CGPoint(x: box.minX - 26, y: box.midY),
            CGPoint(x: box.maxX + 26, y: box.midY),
        ]
        var best = bounds.origin
        var room: CGFloat = -.infinity
        for candidate in candidates {
            let point = AnnotationCreation.clamped(candidate, to: bounds)
            let distance = Plane.signedDistance(from: point, toRectangle: box)
            if distance >= 26 { return point }
            if distance > room {
                best = point
                room = distance
            }
        }
        return best
    }

    /// The centre-to-tip ray chooses a side. Retain the previous side near a diagonal
    /// only while the tip still projects beyond its edge.
    init?(box: CGRect, size: TextSize, target: CalloutTarget) {
        guard box.width > 0, box.height > 0 else { return nil }
        let tip = target.point
        let dx = tip.x - box.midX
        let dy = tip.y - box.midY
        let x = abs(dx) / box.width
        let y = abs(dy) / box.height
        let vertical: Side = dy < 0 ? .top : .bottom
        let horizontal: Side = dx < 0 ? .left : .right
        let gapX = abs(dx) - box.width / 2
        let gapY = abs(dy) - box.height / 2
        guard max(gapX, gapY) >= 4 else { return nil }
        let alongX: Bool
        if gapX < 4 {
            alongX = true
        } else if gapY < 4 {
            alongX = false
        } else if target.side == vertical {
            alongX = x <= y * 1.1
        } else if target.side == horizontal {
            alongX = y > x * 1.1
        } else {
            alongX = y >= x
        }

        self.box = box
        side = alongX ? vertical : horizontal
        let radius = min(size.backgroundRadius, min(box.width, box.height) / 2)
        self.radius = radius
        let span = alongX ? box.width : box.height
        let half = min(12, size.points * 0.3, (span - 2 * radius) / 2)
        guard half > 0 else { return nil }
        let projection = alongX ? dx / (2 * y) : dy / (2 * x)
        let limit = span / 2 - radius - half
        let offset = min(limit, max(-limit, projection))
        let center = alongX ? box.midX + offset : box.midY + offset
        let delta = side == .top || side == .right ? half : -half
        func base(_ value: CGFloat) -> CGPoint {
            if alongX { return CGPoint(x: value, y: dy < 0 ? box.minY : box.maxY) }
            return CGPoint(x: dx < 0 ? box.minX : box.maxX, y: value)
        }
        triangle = [base(center - delta), tip, base(center + delta)]
    }

    /// One clockwise contour avoids an antialiased seam along the base of the triangle.
    var path: CGPath {
        let path = CGMutablePath()
        let corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
        ]
        path.move(to: CGPoint(x: box.minX + radius, y: box.minY))
        for (i, edge) in Side.allCases.enumerated() {
            if edge == side {
                for vertex in triangle { path.addLine(to: vertex) }
            }
            path.addArc(
                tangent1End: corners[(i + 1) % 4], tangent2End: corners[(i + 2) % 4], radius: radius
            )
        }
        path.closeSubpath()
        return path
    }
}

extension Annotation {
    func hitsTail(at point: CGPoint) -> Bool {
        guard !box.contains(point), let tail = calloutGeometry else { return false }
        return Plane.distance(from: point, toPolygon: tail.triangle) == 0
    }

    var calloutGeometry: CalloutGeometry? {
        guard kind == .text, style.textBackground == .callout, let callout else { return nil }
        return CalloutGeometry(box: box, size: style.textSize, target: callout)
    }

    /// Remember which side won for the next sample, including when the box moves around the tip.
    mutating func connectCallout(to tip: CGPoint, previous: CalloutTarget.Side? = nil) {
        callout = CalloutTarget(point: tip, side: previous)
        let side = calloutGeometry?.side
        callout?.side = side
    }
}
