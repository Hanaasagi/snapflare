import AppKit

/// How the words of a text annotation are set and drawn (F-005, ADR-021): the font, the room
/// round the words, the size of the box, and the drawing itself.
///
/// The text view the user types in, the box that is stored in the annotation and the renderer
/// that draws the text on the screen and into the exported picture all use this, so they agree on
/// where each word is. The words are set by one TextKit 1 stack, with no wrapping and no room at
/// the edges of a line: a line is as long as it is typed, and a new line is the user's.
///
/// Nothing here touches the main actor or a window, so it can run wherever an export does. The
/// stack is made anew for each call and not shared.
enum TextLayout {
    /// The container is not meant to ever be full: a line ends where the user ends it. The text
    /// view of the editor has a container of the same size, so that it breaks nothing either.
    static let containerSize = CGSize(width: 10_000_000, height: 10_000_000)

    // MARK: The look

    /// The font of a text of `size`, from 12 to 96 points: the system font, semibold.
    static func font(for size: TextSize) -> NSFont {
        .systemFont(ofSize: size.points, weight: .semibold)
    }

    /// The room between the words and the edge of the box, to each side: 30% and 15% of the font
    /// size, in whole points.
    static func padding(for size: TextSize) -> CGSize {
        CGSize(width: (size.points * 0.3).rounded(), height: (size.points * 0.15).rounded())
    }

    /// How round the corners of the background are: 20% of the font size, in whole points.
    static func cornerRadius(for size: TextSize) -> CGFloat {
        size.backgroundRadius
    }

    /// The color of the words: the color of the style, or when the text has a background, the one
    /// that can be read on it.
    static func textColor(of style: AnnotationStyle) -> AnnotationColor {
        style.textBackground != .none ? style.color.textColorOnBackground : style.color
    }

    /// What the words are set with. Left aligned whatever the language is: text that runs right
    /// to left would otherwise go to the far right of a container this wide.
    static func attributes(for style: AnnotationStyle) -> [NSAttributedString.Key: Any] {
        let color = textColor(of: style).rgb
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        return [
            .font: font(for: style.textSize),
            .foregroundColor: NSColor(
                srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1),
            .paragraphStyle: paragraph,
        ]
    }

    // MARK: The box

    /// How large the box of a text is: the words, and the room round them. The words are as wide
    /// as the longest line and as high as the lines are; a line break at the end makes room for
    /// the line after it, and nothing at all is one line high.
    static func boxSize(of text: String, size: TextSize) -> CGSize {
        let stack = Stack(text: text, attributes: attributes(for: AnnotationStyle(textSize: size)))
        let used = stack.usedSize(of: text, font: font(for: size))
        let padding = padding(for: size)
        return CGSize(
            width: used.width + 2 * padding.width, height: used.height + 2 * padding.height)
    }

    /// The annotation of `text`, whose box has its top left corner at `origin` and the size the
    /// words take up.
    static func annotation(
        _ text: String, at origin: CGPoint, style: AnnotationStyle, id: Annotation.ID
    ) -> Annotation {
        let size = boxSize(of: text, size: style.textSize)
        return Annotation(
            id: id, kind: .text, start: origin,
            end: CGPoint(x: origin.x + size.width, y: origin.y + size.height), text: text,
            style: style)
    }

    // MARK: Drawing

    /// Draws the words of `text` with their top left corner at `origin`, which is the corner of
    /// the box plus the room round the words. `context` is in image points with the y axis down,
    /// the way the renderer sets it up.
    static func draw(
        _ text: String, style: AnnotationStyle, at origin: CGPoint, in context: CGContext
    ) {
        guard !text.isEmpty else { return }
        let stack = Stack(text: text, attributes: attributes(for: style))
        let glyphs = stack.manager.glyphRange(for: stack.container)

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        stack.manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }

    /// Draws the digit of a step marker centred in `box` (M12.3): half the diameter in size, in
    /// the colour that reads on the circle, shrunk to fit when the number is wide (100 and up).
    /// `context` is in image points with the y axis down, the way the renderer sets it up.
    static func drawStepDigit(
        _ number: Int, in box: CGRect, diameter: CGFloat, on background: AnnotationColor,
        in context: CGContext
    ) {
        let text = "\(number)" as NSString
        let rgb = background.textColorOnBackground.rgb
        let color = NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        func attributes(_ size: CGFloat) -> [NSAttributedString.Key: Any] {
            [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color]
        }
        var fontSize = StepCounter.digitFontSize(diameter: diameter)
        let maxWidth = StepCounter.digitMaxWidth(diameter: diameter)
        var size = text.size(withAttributes: attributes(fontSize))
        if size.width > maxWidth, size.width > 0 {
            fontSize *= maxWidth / size.width
            size = text.size(withAttributes: attributes(fontSize))
        }
        let origin = CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        text.draw(at: origin, withAttributes: attributes(fontSize))
    }

    // MARK: The stack

    /// One TextKit 1 stack for one text: storage, layout manager and a container that does not
    /// wrap.
    private struct Stack {
        let storage: NSTextStorage
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: TextLayout.containerSize)

        init(text: String, attributes: [NSAttributedString.Key: Any]) {
            storage = NSTextStorage(string: text, attributes: attributes)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
        }

        /// The size of the words, in whole points: the area TextKit says is used. That includes
        /// the line after a line break at the end, which is as high as the one before it and
        /// has no width. An empty text has no line to lay out, and the one the cursor is on would
        /// be as high as the default font makes it, so it is one line of `font`.
        func usedSize(of text: String, font: NSFont) -> CGSize {
            manager.ensureLayout(for: container)
            let used = manager.usedRect(for: container)
            let height = text.isEmpty ? manager.defaultLineHeight(for: font) : used.height
            return CGSize(width: ceil(used.width), height: ceil(height))
        }
    }
}
