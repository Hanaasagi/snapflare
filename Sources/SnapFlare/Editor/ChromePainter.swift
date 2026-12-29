import AppKit

/// Draws the selection of an annotation and the marks of a region (M10.7), from the geometry of
/// `ObjectChrome` and `FrameChrome`. The canvas of the editor draws the selection of an
/// annotation and the choice of a crop with it, and the layer of the quick edit draws the marks
/// of its region and the selection of an annotation over the region.
///
/// Everything is as large on the screen at every zoom: the caller says how large a point of the
/// screen is in the units of the context, `unit`. The colors are here and the numbers are
/// `SelectionChrome`.
enum ChromePainter {
    /// What the drawing depends on besides the geometry.
    struct Style: Equatable {
        /// The color of the frame, the thin line and the ring of the handles: the accent color of
        /// the system, which a test sets to one it can look for.
        var accent: CGColor
        /// Increase Contrast is on in the settings of the system: the lines are thicker and the
        /// halos and keylines stronger.
        var increasesContrast = false

        /// The accent color and the contrast that the system has now.
        @MainActor
        static var system: Style {
            Style(
                accent: NSColor.controlAccentColor.cgColor,
                increasesContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        }

        /// The width of the thin line of a line or a stroke, in points of the screen.
        var hairlineWidth: CGFloat {
            increasesContrast ? SelectionChrome.strongHairlineWidth : SelectionChrome.hairlineWidth
        }

        /// How much thicker the marks of a region are, in points of the screen.
        var markBoost: CGFloat { increasesContrast ? 1 : 0 }
    }

    private static let white = CGColor(gray: 1, alpha: 1)

    // MARK: The object family

    /// The frame, the thin line and the handles of an annotation. The context is the one that
    /// the annotation's coordinates are in; the selection is drawn over what is there, and is
    /// not cut at the edge of the picture.
    ///
    /// - Parameters:
    ///   - active: The handle that the mouse is on, which is a little larger, or that it
    ///     presses, which is filled with the accent color.
    static func draw(
        _ chrome: ObjectChrome, active: AnnotationHandle? = nil, isPressed: Bool = false,
        unit: CGFloat, style: Style, in context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        if let frame = chrome.frame {
            // The accent line with a white halo on both sides, so that it shows on a dark
            // picture and on one that has the accent color.
            let line = (style.increasesContrast ? 2 : 1) * unit
            let halo = (style.increasesContrast ? 1.5 : 1) * unit
            context.setLineJoin(.miter)
            context.setStrokeColor(CGColor(gray: 1, alpha: style.increasesContrast ? 1 : 0.85))
            context.setLineWidth(line + 2 * halo)
            context.stroke(frame)
            context.setStrokeColor(style.accent)
            context.setLineWidth(line)
            context.stroke(frame)
        }

        if let first = chrome.path.first {
            // Only the accent color: a line with a white edge would be two lines on a picture
            // that is full of them.
            let width = style.hairlineWidth * unit
            context.setLineCap(.round)
            context.setLineJoin(.round)
            if chrome.path.count == 1 {
                context.setFillColor(style.accent)
                context.fillEllipse(
                    in: CGRect(
                        x: first.x - width / 2, y: first.y - width / 2, width: width, height: width)
                )
            } else {
                context.setStrokeColor(style.accent)
                context.setLineWidth(width)
                context.addLines(between: chrome.path)
                context.strokePath()
            }
        }

        if let tether = chrome.tether {
            // The guide of a bent arrow: dashed, so it is not taken for part of the arrow, and
            // under the handles, so the round one covers its end (M11.11).
            let dash = SelectionChrome.bendTetherDash * unit
            context.setStrokeColor(style.accent)
            context.setLineWidth(style.hairlineWidth * unit)
            context.setLineCap(.round)
            context.setLineDash(phase: 0, lengths: [dash, dash])
            context.move(to: tether.from)
            context.addLine(to: tether.to)
            context.strokePath()
            context.setLineDash(phase: 0, lengths: [])
        }

        for handle in chrome.handles {
            drawDisc(
                handle, isActive: handle.handle == active, isPressed: isPressed, unit: unit,
                style: style, in: context)
        }
    }

    /// A white disc with a ring in the accent color and a soft shadow; larger by 2 points while
    /// the mouse is on it, and filled with the accent color, with a white ring, while it is
    /// pressed.
    private static func drawDisc(
        _ handle: ObjectChrome.Handle, isActive: Bool, isPressed: Bool, unit: CGFloat,
        style: Style, in context: CGContext
    ) {
        let diameter = handle.diameter + (isActive ? 2 * unit : 0)
        let ring = (style.increasesContrast ? 2 : 1.5) * unit
        let outer = CGRect(
            x: handle.center.x - diameter / 2, y: handle.center.y - diameter / 2,
            width: diameter, height: diameter)
        let pressed = isActive && isPressed

        context.saveGState()
        context.setShadow(offset: .zero, blur: 2, color: CGColor(gray: 0, alpha: 0.3))
        context.setFillColor(pressed ? style.accent : white)
        context.fillEllipse(in: outer)
        context.restoreGState()

        context.setStrokeColor(pressed ? white : style.accent)
        context.setLineWidth(ring)
        context.strokeEllipse(in: outer.insetBy(dx: ring / 2, dy: ring / 2))
    }

    // MARK: The frame family

    /// The brackets and the bars: white, outside the region, with a thin dark line round each so
    /// that they show on a light picture too. The dark line of a mark that is outside the region
    /// stays outside it as well: what the region has is not covered, not even by a keyline.
    static func draw(_ chrome: FrameChrome, style: Style, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        let unit = chrome.unit
        context.setLineJoin(.miter)

        // The keyline is a line twice as wide as it shows, drawn under the white mark, which
        // covers its inner half.
        func mark(_ outline: [CGPoint]) {
            let path = CGMutablePath()
            path.addLines(between: outline)
            path.closeSubpath()
            context.saveGState()
            if chrome.isOutside(outline) {
                context.addRect(context.boundingBoxOfClipPath)
                context.addRect(chrome.region)
                context.clip(using: .evenOdd)
            }
            context.addPath(path)
            context.setStrokeColor(CGColor(gray: 0, alpha: style.increasesContrast ? 0.8 : 0.42))
            context.setLineWidth(2 * unit)
            context.strokePath()
            context.restoreGState()
            context.addPath(path)
            context.setFillColor(white)
            context.fillPath()
        }
        for bracket in chrome.brackets {
            mark(bracket.outline)
        }
        for bar in chrome.bars {
            mark(bar.outline)
        }
    }

    /// The line round a region: white, 1 point outside it, and the dark keyline 1 point further
    /// out. Neither is over what the region has, so that the edge of it is where the white
    /// starts.
    static func drawLine(
        of region: CGRect, unit: CGFloat, style: Style, in context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }
        let width = (style.increasesContrast ? 2 : 1) * unit
        context.setLineJoin(.miter)
        context.setLineWidth(width)
        context.setStrokeColor(white)
        context.stroke(region.insetBy(dx: -width / 2, dy: -width / 2))
        context.setStrokeColor(CGColor(gray: 0, alpha: style.increasesContrast ? 0.8 : 0.42))
        context.stroke(region.insetBy(dx: -width * 1.5, dy: -width * 1.5))
    }
}
