import AppKit
import Testing

@testable import SnapFlare

/// How a text is laid out (F-005, M3.2b): the font, the room round the words, the size of the box.
/// The box has to be what the text view of the editor and the renderer agree on, so these tests
/// check it against what TextKit says about the same words in another way, and against the table
/// of the specification.
@Suite("TextLayout")
struct TextLayoutTests {
    /// The font sizes of the specification, which the three widths stand for.
    private let sizes: [(width: AnnotationWidth, points: CGFloat)] = [
        (.thin, 16), (.medium, 24), (.thick, 36),
    ]

    private func box(_ text: String, _ width: AnnotationWidth = .medium) -> CGSize {
        TextLayout.boxSize(of: text, width: width)
    }

    /// The height of a line of the font of `width`, the way TextKit would set it.
    private func lineHeight(_ width: AnnotationWidth) -> CGFloat {
        ceil(NSLayoutManager().defaultLineHeight(for: TextLayout.font(for: width)))
    }

    // MARK: Font and room

    @Test("the font is the system font, semibold, of 16, 24 or 36 points")
    func font() {
        for (width, points) in sizes {
            let font = TextLayout.font(for: width)
            #expect(font == NSFont.systemFont(ofSize: points, weight: .semibold), "\(width)")
            #expect(font.pointSize == points)
        }
    }

    @Test("the room round the words and the roundness of a background follow the table")
    func roomAndRoundness() {
        let table: [(AnnotationWidth, horizontal: CGFloat, vertical: CGFloat, radius: CGFloat)] = [
            (.thin, 5, 2, 3), (.medium, 7, 4, 5), (.thick, 11, 5, 7),
        ]
        for (width, horizontal, vertical, radius) in table {
            #expect(TextLayout.padding(for: width) == CGSize(width: horizontal, height: vertical))
            #expect(TextLayout.cornerRadius(for: width) == radius)
        }
    }

    @Test("the words are the color, or on a background the color that reads on it")
    func colors() {
        for color in AnnotationColor.allCases {
            let plain = AnnotationStyle(color: color)
            let backed = AnnotationStyle(color: color, isFilled: true)
            #expect(TextLayout.textColor(of: plain) == color)
            #expect(TextLayout.textColor(of: backed) == color.textColorOnBackground)
        }
    }

    @Test("the words are set with the font and the color, and are always left aligned")
    func attributes() throws {
        let style = AnnotationStyle(color: .blue, width: .thick, isFilled: true)
        let attributes = TextLayout.attributes(for: style)
        #expect(attributes[.font] as? NSFont == TextLayout.font(for: .thick))

        let color = try #require(attributes[.foregroundColor] as? NSColor)
        let white = try #require(color.usingColorSpace(.sRGB))
        #expect(white.redComponent == 1 && white.greenComponent == 1 && white.blueComponent == 1)

        // Text that runs right to left would be set at the far right of a container this wide.
        let paragraph = try #require(attributes[.paragraphStyle] as? NSParagraphStyle)
        #expect(paragraph.alignment == .left)
    }

    // MARK: The box

    @Test("the box of one line is the words with the room round them", arguments: [0, 1, 2])
    func oneLine(index: Int) {
        let (width, _) = sizes[index]
        let font = TextLayout.font(for: width)
        let padding = TextLayout.padding(for: width)
        let words = NSAttributedString(string: "Hello", attributes: [.font: font]).size()

        let size = box("Hello", width)
        #expect(abs(size.width - (ceil(words.width) + 2 * padding.width)) <= 1, "\(width)")
        #expect(size.height == lineHeight(width) + 2 * padding.height, "\(width)")
    }

    @Test("a longer word makes a wider box and a larger size makes a larger one")
    func growth() {
        #expect(box("Hello World").width > box("Hello").width)
        #expect(box("Hello", .thin).width < box("Hello", .medium).width)
        #expect(box("Hello", .medium).width < box("Hello", .thick).width)
        #expect(box("Hello", .thin).height < box("Hello", .medium).height)
        #expect(box("Hello", .medium).height < box("Hello", .thick).height)
    }

    @Test("lines are as wide as the longest and make the box one line higher each")
    func lines() {
        let one = box("Hello")
        let two = box("Hello\nWorld!")
        let three = box("Hello\nWorld!\nHi")
        #expect(two.width == max(box("Hello").width, box("World!").width))
        #expect(three.width == two.width)
        // A line is a line high; what the rounding adds is less than a point to a line.
        let line = lineHeight(.medium)
        #expect(abs(two.height - (one.height + line)) <= 2)
        #expect(abs(three.height - (one.height + 2 * line)) <= 3)
    }

    @Test("a line break at the end makes room for the line that comes after it")
    func trailingLineBreak() {
        let line = lineHeight(.medium)
        let plain = box("Hello")
        let broken = box("Hello\n")
        let twice = box("Hello\n\n")
        #expect(broken.width == plain.width)
        #expect(twice.width == plain.width)
        #expect(abs(broken.height - (plain.height + line)) <= 2)
        #expect(abs(twice.height - (plain.height + 2 * line)) <= 3)
        // The box is as wide as the words and not as the container, which is millions of points.
        #expect(broken.width < 1000)
    }

    @Test("a text with nothing in it has the room round a line and the width of the room")
    func empty() {
        let padding = TextLayout.padding(for: .medium)
        let size = box("")
        #expect(size.width == 2 * padding.width)
        #expect(size.height == lineHeight(.medium) + 2 * padding.height)
        // Nothing is wider than the room, but a line break makes a second line.
        #expect(box("\n").height > size.height)
    }

    @Test("Chinese, mixed words and emoji have a box too, and the box grows with them")
    func otherScripts() {
        let padding = TextLayout.padding(for: .medium)
        let chinese = box("你好")
        let words = NSAttributedString(
            string: "你好", attributes: [.font: TextLayout.font(for: .medium)])
        #expect(abs(chinese.width - (ceil(words.size().width) + 2 * padding.width)) <= 1)
        #expect(chinese.height > 2 * padding.height)

        #expect(box("Mix 中文 and English 123").width > box("Mix ").width)
        #expect(box("Mix 中文").height >= box("Mix").height - 1)

        let emoji = box("😀")
        #expect(emoji.width > 2 * padding.width)
        #expect(emoji.height > 2 * padding.height)
    }

    @Test("a tab is room, and lines that are only spaces are as wide as the spaces")
    func whitespace() {
        let padding = TextLayout.padding(for: .medium)
        #expect(box("a\tb").width > box("ab").width)
        #expect(box("    ").width > 2 * padding.width)
    }

    @Test("the same words have the same box wherever they are measured")
    func steady() {
        for text in ["Hello", "你好，世界", "Mix 中文 and English 123", "one\ntwo\n"] {
            #expect(box(text) == box(text), "\(text)")
        }
    }
}
