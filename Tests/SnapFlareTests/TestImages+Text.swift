import AppKit

extension TestImages {
    /// A white picture of `width` × `height` pixels with the text of each of `lines` drawn in the
    /// system font, at `size` pixels, from the point given (top left corner, y grows downward).
    /// Meant for a text recognizer to read: the text is dark, plain and large.
    static func page(
        width: Int, height: Int, size: CGFloat, lines: [(text: String, at: CGPoint)]
    ) -> CGImage {
        drawn(width: width, height: height) { context in
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            for line in lines {
                NSAttributedString(
                    string: line.text,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: size),
                        .foregroundColor: NSColor(white: 0.1, alpha: 1),
                    ]
                ).draw(at: line.at)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// How wide `text` is when `page` draws it at `size` pixels, in pixels.
    static func width(of text: String, size: CGFloat) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size)])
            .size().width
    }
}
