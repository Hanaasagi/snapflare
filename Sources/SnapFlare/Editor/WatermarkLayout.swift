import AppKit
import CoreGraphics

/// Where the words of the one global watermark go (M11.9, F-023). It is pure arithmetic and text
/// measurement: no window, no state, no clock. The canvas and the export both draw by it, so what
/// is on the screen is what comes out.
///
/// The layout is in image points, with the origin at the top left of the picture and y growing
/// downward. The words run from the lower left to the upper right, 30 degrees up, so the angle is
/// negative in these coordinates. One full text is centered; the rows around it are staggered by
/// half the horizontal repeat. The size of the words comes from the short side of the picture and
/// the measured text; a long text is shrunk until it fits, down to a readable floor, and past that
/// the edges are allowed to cut it.
enum WatermarkLayout {
    /// One occurrence of the words.
    struct Placement: Equatable, Sendable {
        /// Where the center of the words goes, in image points.
        var center: CGPoint
        /// How large the words are, in points.
        var fontSize: CGFloat
        /// The measured box of the words at that size.
        var textSize: CGSize
    }

    /// The angle of the words: 30 degrees up from left to right, in a y-down context.
    static let angle: CGFloat = -.pi / 6
    /// The smallest the words are shrunk to. Past this the text is kept readable and the edges cut
    /// it, rather than making it too small to read.
    static let minimumFontSize: CGFloat = 8
    /// The first size, from the short side of the picture. A watermark is a hint over the picture,
    /// not a headline: about 2% of the short side, kept between a readable floor and a ceiling so
    /// a small selection is not shouted at and a large one is not covered in giant words
    /// (M11.9 acceptance: the first 3.5% / 14...48 was too loud on a 702 × 386 selection).
    static func initialFontSize(for canvas: CGSize) -> CGFloat {
        min(max(min(canvas.width, canvas.height) * 0.018, 9), 24)
    }

    /// The repeat distances. The room around the words is the same in both directions (`gap`),
    /// but the pitch also answers to the canvas: a wide, short picture must still get several
    /// rows, and a narrow, tall one several columns, or a big gap on a small side would leave a
    /// single line of words (M11.9 acceptance: 748 × 202 showed one row). So the pitch is the
    /// canvas divided by a target count of lines, clamped between "the words plus a breath" and
    /// "the words plus the full room": on a big canvas the room wins and the texture is airy; on
    /// a small side the count wins and the words come closer, but never touch.
    static func pitch(
        textSize: CGSize, canvas: CGSize, density: WatermarkDensity, gap: CGFloat
    ) -> (dx: CGFloat, dy: CGFloat) {
        let c = abs(Darwin.cos(angle))
        let s = abs(Darwin.sin(angle))
        let rw = textSize.width * c + textSize.height * s
        let rh = textSize.width * s + textSize.height * c
        let rows: CGFloat = density == .sparse ? 3 : 5
        let cols: CGFloat = density == .sparse ? 4 : 6
        let dx = min(max(canvas.width / cols, rw + 2 * gap / 5), rw + gap)
        let dy = min(max(canvas.height / rows, rh + 2 * gap / 5), rh + gap)
        return (dx, dy)
    }

    /// The occurrences that cover `canvas`, or only `visible` when it is given (a long picture
    /// draws only what is on the screen). The text is the stripped text; an empty one has none.
    static func placements(
        text: String, canvas: CGSize, visible: CGRect? = nil,
        density: WatermarkDensity = .sparse
    ) -> [Placement] {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, canvas.width > 0, canvas.height > 0 else { return [] }

        var size = initialFontSize(for: canvas)
        var box = measure(words, fontSize: size)
        let cos = abs(Darwin.cos(angle))
        let sin = abs(Darwin.sin(angle))
        // Shrink while the rotated box does not fit, but not past the readable floor.
        while size > Self.minimumFontSize,
            box.width * cos + box.height * sin > canvas.width
                || box.width * sin + box.height * cos > canvas.height
        {
            size = max(Self.minimumFontSize, size * 0.85)
            box = measure(words, fontSize: size)
        }

        // A brick lattice of tilted words: the rows run across the picture, the odd rows half a
        // pitch along, so the watermark reads as an even texture instead of diagonal stripes.
        // The room around the words is generous: it is a hint over the picture, not a grid of
        // labels (M11.9 acceptance: the first perpendicular rows looked stripey and too tight).
        // The pitch comes from the box the tilted words actually cover, plus the same room in
        // both directions, so the texture is even for a short word and a long one alike: a pitch
        // from the unrotated box left long words nearly touching row to row while column to
        // column stayed wide (M11.9 acceptance: "some gaps big, some small").
        let gap = size * density.gapScale
        let (dx, dy) = pitch(
            textSize: box, canvas: canvas, density: density, gap: gap)
        let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let reach = visible ?? CGRect(origin: .zero, size: canvas)

        let rowMin = Int(floor((reach.minY - center.y) / dy))
        let rowMax = Int(ceil((reach.maxY - center.y) / dy))
        var result: [Placement] = []
        for row in rowMin...rowMax {
            let stagger = row.isMultiple(of: 2) ? 0 : dx / 2
            let y = center.y + CGFloat(row) * dy
            let colMin = Int(floor((reach.minX - center.x - stagger) / dx))
            let colMax = Int(ceil((reach.maxX - center.x - stagger) / dx))
            for col in colMin...colMax {
                let x = center.x + CGFloat(col) * dx + stagger
                let place = Placement(
                    center: CGPoint(x: x, y: y), fontSize: size, textSize: box)
                if Self.bounds(of: place).intersects(reach) {
                    result.append(place)
                }
            }
        }
        return result
    }

    /// The axis-aligned box of one occurrence, in image points.
    static func bounds(of place: Placement) -> CGRect {
        let cos = abs(Darwin.cos(angle))
        let sin = abs(Darwin.sin(angle))
        let width = place.textSize.width * cos + place.textSize.height * sin
        let height = place.textSize.width * sin + place.textSize.height * cos
        return CGRect(
            x: place.center.x - width / 2, y: place.center.y - height / 2,
            width: width, height: height)
    }

    /// Draws the watermark over the picture. The context is already in image points, y down, and
    /// clipped to the picture; the decoration's margin is not part of it.
    static func draw(
        _ settings: WatermarkSettings, picture: CGRect, in context: CGContext,
        visible: CGRect? = nil
    ) {
        guard settings.isPresent, settings.opacity > 0 else { return }
        let canvas = picture.size
        // The reach is in the picture's own coordinates: a caller's visible rect is in image
        // coordinates and moves with the picture; with none, the whole picture is the reach.
        // Offsetting the default too shifted the lattice off a cropped picture (M11.9: a quick
        // edit's cut showed watermark only over part of itself).
        let reach =
            visible.map { $0.offsetBy(dx: -picture.minX, dy: -picture.minY) }
            ?? CGRect(origin: .zero, size: canvas)
        let places = placements(
            text: settings.text, canvas: canvas, visible: reach, density: settings.density)
        guard !places.isEmpty else { return }
        let rgb = settings.color.rgb
        let color = NSColor(
            srgbRed: rgb.red, green: rgb.green, blue: rgb.blue,
            alpha: CGFloat(settings.opacity) / 100)
        context.saveGState()
        context.translateBy(x: picture.minX, y: picture.minY)
        for place in places {
            context.saveGState()
            context.translateBy(x: place.center.x, y: place.center.y)
            context.rotate(by: angle)
            drawText(
                settings.renderedText, fontSize: place.fontSize, color: color,
                at: CGPoint(x: -place.textSize.width / 2, y: -place.textSize.height / 2),
                in: context)
            context.restoreGState()
        }
        context.restoreGState()
    }

    // MARK: Text

    /// The box of the words at a size, in whole points, as the text tool measures its own.
    static func measure(_ text: String, fontSize: CGFloat) -> CGSize {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let stack = Stack(text: text, font: font)
        return stack.usedSize
    }

    private static func drawText(
        _ text: String, fontSize: CGFloat, color: NSColor, at origin: CGPoint,
        in context: CGContext
    ) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        let stack = Stack(
            text: text, font: font,
            attributes: [.foregroundColor: color, .paragraphStyle: paragraph])
        let glyphs = stack.manager.glyphRange(for: stack.container)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        stack.manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }

    /// One TextKit 1 stack for one measurement or draw, as `TextLayout` has.
    private struct Stack {
        let storage: NSTextStorage
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 10_000_000, height: 10_000_000))

        init(text: String, font: NSFont, attributes: [NSAttributedString.Key: Any] = [:]) {
            var all: [NSAttributedString.Key: Any] = [.font: font]
            for (key, value) in attributes { all[key] = value }
            storage = NSTextStorage(string: text, attributes: all)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
        }

        var usedSize: CGSize {
            manager.ensureLayout(for: container)
            let used = manager.usedRect(for: container)
            let height =
                storage.string.isEmpty
                ? manager.defaultLineHeight(
                    for: storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
                        ?? .systemFont(ofSize: 14))
                : used.height
            return CGSize(width: ceil(used.width), height: ceil(height))
        }
    }
}
