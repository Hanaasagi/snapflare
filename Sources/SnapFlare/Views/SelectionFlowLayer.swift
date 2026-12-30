import AppKit
import QuartzCore

/// Draws the selection flow (F-024): two comets round the border, an ice-blue head with a fading
/// tail, a soft glow outward. A layer of its own so a frame redraws only this ring, never the
/// screenshot, the mask, the toolbar or the canvas. It takes no hits and is never exported.
///
/// The path gradient cannot be a single linear or angular gradient on a rectangle, so each comet
/// is drawn as short pieces along the path, each colored by its progress (the prompt allows an
/// equivalent efficient drawing). The glow is clipped to the outside of the selection, so the
/// interior is never tinted.
final class SelectionFlowLayer: CALayer {
    /// The geometry, gradient and tunable numbers.
    var flow = SelectionFlow()
    /// The selection in this layer's own coordinates (its bounds inset by the glow margin).
    var selectionRect: CGRect = .zero
    /// The first head's distance along the perimeter.
    var head: CGFloat = 0
    /// The overall fade of the flow, 0…1.
    var flowOpacity: CGFloat = 0
    /// The last selection, to tell a move (full redraw) from a still frame (partial redraw).
    private var lastRect: CGRect = .zero

    override init() {
        super.init()
        isOpaque = false
        backgroundColor = nil
    }

    override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? SelectionFlowLayer {
            flow = other.flow
            selectionRect = other.selectionRect
            head = other.head
            flowOpacity = other.flowOpacity
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// No implicit animations. The driver places and redraws this layer explicitly each frame;
    /// an animated frame would lag the selection and stretch the cached contents (the flow must
    /// sit on the border in lockstep with it, F-024).
    override func action(forKey event: String) -> CAAction? {
        NSNull()
    }

    /// The margin the layer needs around the selection for the glow.
    static func margin(for flow: SelectionFlow) -> CGFloat {
        (flow.parameters.glowWidth + flow.parameters.lineWidth) / flow.parameters.scale + 1
    }

    /// Put the layer over a selection given in the host's own coordinates (y-up or y-down alike);
    /// the frame is just the selection grown by the glow margin, no extra flip.
    func update(rect: CGRect, output: SelectionFlowPlayback.Output) {
        let m = Self.margin(for: flow)
        let oldHead = head
        let oldOpacity = flowOpacity
        let still = rect == lastRect
        frame = rect.insetBy(dx: -m, dy: -m)
        selectionRect = CGRect(x: m, y: m, width: rect.width, height: rect.height)
        head = output.head
        flowOpacity = output.opacity
        lastRect = rect
        // A still selection only moves the comets: redraw just their old and new spans, keeping
        // the rest of the backing. A move or a fade boundary redraws the whole layer.
        if still, oldOpacity > 0, flowOpacity > 0 {
            let pad =
                (flow.parameters.lineWidth + flow.parameters.glowWidth) / flow.parameters.scale + 1
            let dirty = cometBounds(head: oldHead)
                .union(cometBounds(head: head))
                .insetBy(dx: -pad, dy: -pad)
            setNeedsDisplay(dirty)
        } else {
            setNeedsDisplay()
        }
    }

    /// The bounding box of both comets at a head distance, in this layer's coordinates.
    private func cometBounds(head: CGFloat) -> CGRect {
        guard let perimeter = SelectionFlow.perimeter(of: selectionRect) else { return .null }
        let length = flow.length(perimeter: perimeter)
        guard length > 0 else { return .null }
        let step = max(flow.parameters.step / flow.parameters.scale, 0.5)
        var box = CGRect.null
        for h in flow.heads(first: head, perimeter: perimeter) {
            let tail = flow.tailStart(head: h, perimeter: perimeter, length: length)
            var s: CGFloat = 0
            while s <= length {
                let pt = SelectionFlow.point(at: tail + s, of: selectionRect)
                box = box.union(CGRect(x: pt.x, y: pt.y, width: 0, height: 0))
                s += step
            }
        }
        return box
    }

    override func draw(in ctx: CGContext) {
        guard flowOpacity > 0 else { return }
        guard let perimeter = SelectionFlow.perimeter(of: selectionRect) else { return }
        let length = flow.length(perimeter: perimeter)
        guard length > 0 else { return }
        let p = flow.parameters
        let lineWidth = p.lineWidth / p.scale
        let glow = p.glowWidth / p.scale
        let step = max(p.step / p.scale, 0.5)
        // The path math is y-down (origin top left). Normalize the context to y-down whatever the
        // host: a plain layer draws y-up (CTM d > 0) and is flipped here; a flipped host's layer
        // already draws y-down (CTM d < 0) and is left alone. The layer thus needs no host knowledge.
        ctx.saveGState()
        if ctx.ctm.d >= 0 {
            ctx.translateBy(x: 0, y: bounds.height)
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.setLineCap(.round)

        for h in flow.heads(first: head, perimeter: perimeter) {
            let tail = flow.tailStart(head: h, perimeter: perimeter, length: length)
            // The comet as short pieces, each with its progress from tail (0) to head (1).
            var pieces: [(from: CGPoint, to: CGPoint, u: CGFloat)] = []
            var s: CGFloat = 0
            while s < length {
                let s1 = min(s + step, length)
                let u = (s + s1) / 2 / length
                pieces.append(
                    (
                        SelectionFlow.point(at: tail + s, of: selectionRect),
                        SelectionFlow.point(at: tail + s1, of: selectionRect),
                        u
                    ))
                s = s1
            }

            // Glow: wider, fainter passes, clipped to the outside so the interior stays clean.
            ctx.saveGState()
            let clip = CGMutablePath()
            clip.addRect(bounds)
            clip.addRect(selectionRect)
            ctx.addPath(clip)
            ctx.clip(using: .evenOdd)
            for (extra, alpha) in [(2 * glow, 0.12), (glow, 0.25)] {
                ctx.setLineWidth(lineWidth + extra)
                stroke(pieces, ctx: ctx, alpha: alpha)
            }
            ctx.restoreGState()

            // The core line, hugging the existing border. Butt caps tile collinear pieces exactly
            // (round caps overlap at each seam and bead the tail); the glow covers corner notches.
            ctx.setLineCap(.butt)
            ctx.setLineWidth(lineWidth)
            stroke(pieces, ctx: ctx, alpha: 1)
        }
        ctx.restoreGState()
    }

    private func stroke(
        _ pieces: [(from: CGPoint, to: CGPoint, u: CGFloat)],
        ctx: CGContext,
        alpha: CGFloat
    ) {
        for piece in pieces {
            let c = flow.color(at: piece.u)
            let a = c.opacity * flowOpacity * alpha
            guard a > 0.003 else { continue }
            ctx.setStrokeColor(red: c.red, green: c.green, blue: c.blue, alpha: a)
            ctx.beginPath()
            ctx.move(to: piece.from)
            ctx.addLine(to: piece.to)
            ctx.strokePath()
        }
    }
}
