import CoreGraphics
import Foundation

/// The blue flow that runs round a selection's border (F-024, M12.1): two comets half a
/// perimeter apart, clockwise at a constant speed, each an ice-blue head with a fading tail.
/// Pure geometry and color — no AppKit, no clock. The playback state machine lives in
/// `SelectionFlowPlayback`; the drawing in `SelectionFlowLayer`.
struct SelectionFlow: Sendable, Equatable {
    /// The tunable numbers. Lengths and speed are in macOS logical points.
    struct Parameters: Sendable, Equatable {
        /// How many comets run round the border.
        var cometCount: Int = 2
        /// The gap between heads, as a share of the perimeter.
        var spacing: CGFloat = 0.5
        /// Speed of a head along the path, points per second, linear.
        var speed: CGFloat = 142
        /// The longest a comet may be, in points.
        var maxLength: CGFloat = 128
        /// On a small selection the comet is this share of the perimeter instead.
        var lengthShare: CGFloat = 0.39
        /// The width of the core stroke, hugging the existing border; extra width goes outward.
        var lineWidth: CGFloat = 1.25
        /// How far the glow reaches outward, decaying to clear.
        var glowWidth: CGFloat = 3
        /// The fade-in when the flow (re)appears.
        var fadeIn: TimeInterval = 0.17
        /// Where the bright head sits along a comet, from tail (0) to head (1).
        var peak: CGFloat = 0.79
        /// The path is drawn in short pieces of about this length.
        var step: CGFloat = 1.5
        /// Screen points per path point. 1 normally; the editor's canvas divides by its zoom so
        /// the speed, length and widths stay constant in screen points at any magnification.
        var scale: CGFloat = 1

        static let `default` = Parameters()
    }

    /// A color with straight (non-premultiplied) alpha.
    struct RGBA: Sendable, Equatable {
        var red: CGFloat
        var green: CGFloat
        var blue: CGFloat
        var opacity: CGFloat
    }

    /// One gradient stop: position along the comet (0 tail … 1 head), color and opacity.
    struct Stop: Sendable, Equatable {
        var position: CGFloat
        var color: RGBA
    }

    /// The eleven stops of the product prompt, tail to head. The head peaks ice-blue at 79%.
    static let stops: [Stop] = {
        func hex(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> RGBA {
            RGBA(red: r / 255, green: g / 255, blue: b / 255, opacity: a)
        }
        let blue = hex(0, 127, 255, 1)
        return [
            Stop(position: 0.00, color: hex(0, 127, 255, 0)),
            Stop(position: 0.18, color: hex(0, 127, 255, 0.19)),
            Stop(position: 0.46, color: hex(0, 127, 255, 0.72)),
            Stop(position: 0.63, color: blue),
            Stop(position: 0.71, color: hex(3, 157, 255, 1)),
            Stop(position: 0.765, color: hex(70, 220, 255, 1)),
            Stop(position: 0.79, color: hex(194, 246, 255, 1)),
            Stop(position: 0.82, color: hex(66, 210, 255, 1)),
            Stop(position: 0.87, color: blue),
            Stop(position: 0.94, color: hex(0, 127, 255, 0.6)),
            Stop(position: 1.00, color: hex(0, 127, 255, 0)),
        ]
    }()

    var parameters: Parameters

    init(parameters: Parameters = .default) {
        self.parameters = parameters
    }

    /// Non-negative remainder, so a distance behind zero still lands on the path.
    static func mod(_ x: CGFloat, _ m: CGFloat) -> CGFloat {
        guard m > 0 else { return 0 }
        let r = x.truncatingRemainder(dividingBy: m)
        return r >= 0 ? r : r + m
    }

    /// The perimeter of a selection, or nil when it cannot carry a flow (avoids dividing by zero).
    static func perimeter(of rect: CGRect) -> CGFloat? {
        let w = rect.width
        let h = rect.height
        guard w.isFinite, h.isFinite, w > 0, h > 0 else { return nil }
        return 2 * (w + h)
    }

    /// The length of one comet on a perimeter: the cap, or a share of a small perimeter.
    func length(perimeter: CGFloat) -> CGFloat {
        min(parameters.maxLength / parameters.scale, parameters.lengthShare * perimeter)
    }

    /// The point at distance `s` along the clockwise path of `rect`, counted from its top left
    /// with y down: top edge rightward, right edge downward, bottom edge leftward, left edge
    /// upward. The four edges share one distance, so corners are continuous.
    static func point(at s: CGFloat, of rect: CGRect) -> CGPoint {
        let w = rect.width
        let h = rect.height
        let p = 2 * (w + h)
        let d = mod(s, p)
        let x0 = rect.minX
        let y0 = rect.minY
        if d < w {
            return CGPoint(x: x0 + d, y: y0)
        } else if d < w + h {
            return CGPoint(x: x0 + w, y: y0 + (d - w))
        } else if d < 2 * w + h {
            return CGPoint(x: x0 + w - (d - w - h), y: y0 + h)
        } else {
            return CGPoint(x: x0, y: y0 + h - (d - 2 * w - h))
        }
    }

    /// Remap a path distance from one rectangle to another, keeping its edge and its fraction
    /// along that edge. A resize then stretches the flow with the border instead of sliding it
    /// along the edge (the perimeter ratio and the edge ratio differ, F-024).
    static func remap(_ s: CGFloat, from old: CGRect, to new: CGRect) -> CGFloat {
        let oldW = old.width
        let oldH = old.height
        let newW = new.width
        let newH = new.height
        guard oldW > 0, oldH > 0, newW > 0, newH > 0 else {
            let oldP = 2 * (oldW + oldH)
            let newP = 2 * (newW + newH)
            return oldP > 0 ? s * newP / oldP : s
        }
        let d = mod(s, 2 * (oldW + oldH))
        if d < oldW { return d / oldW * newW }  // top
        if d < oldW + oldH { return newW + (d - oldW) / oldH * newH }  // right
        if d < 2 * oldW + oldH { return newW + newH + (d - oldW - oldH) / oldW * newW }  // bottom
        return 2 * newW + newH + (d - 2 * oldW - oldH) / oldH * newH  // left
    }

    /// The color of a comet at progress `u` (0 tail … 1 head), interpolating the stops.
    func color(at u: CGFloat) -> RGBA {
        let t = min(max(u, 0), 1)
        let stops = Self.stops
        if t <= stops[0].position { return stops[0].color }
        for i in 1..<stops.count {
            let hi = stops[i]
            if t <= hi.position {
                let lo = stops[i - 1]
                let span = hi.position - lo.position
                let f = span > 0 ? (t - lo.position) / span : 0
                return RGBA(
                    red: lo.color.red + (hi.color.red - lo.color.red) * f,
                    green: lo.color.green + (hi.color.green - lo.color.green) * f,
                    blue: lo.color.blue + (hi.color.blue - lo.color.blue) * f,
                    opacity: lo.color.opacity + (hi.color.opacity - lo.color.opacity) * f)
            }
        }
        return stops[stops.count - 1].color
    }

    /// Where a comet's tail begins on the path, given its head at `h`.
    func tailStart(head h: CGFloat, perimeter: CGFloat, length: CGFloat) -> CGFloat {
        Self.mod(h - parameters.peak * length, perimeter)
    }

    /// The progress of path position `s` within a comet whose tail is at `a`, or nil when `s`
    /// is outside this comet. Only `0 … 1` is lit.
    func progress(at s: CGFloat, tail a: CGFloat, perimeter: CGFloat, length: CGFloat) -> CGFloat? {
        guard length > 0 else { return nil }
        let d = Self.mod(s - a, perimeter)
        guard d <= length else { return nil }
        return d / length
    }

    /// The head distances of every comet, given the first head at `h`.
    func heads(first h: CGFloat, perimeter: CGFloat) -> [CGFloat] {
        let n = max(parameters.cometCount, 1)
        return (0..<n).map { Self.mod(h + CGFloat($0) * parameters.spacing * perimeter, perimeter) }
    }
}
