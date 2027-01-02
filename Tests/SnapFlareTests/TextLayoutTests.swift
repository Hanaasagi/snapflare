import AppKit
import Testing

@testable import SnapFlare

/// How a text is laid out (F-005, M3.2b): the font, the room round the words, the size of the box.
/// The box has to be what the text view of the editor and the renderer agree on, so these tests
/// check it against what TextKit says about the same words in another way, and against the table
/// of the specification.
@Suite("TextLayout")
struct TextLayoutTests {
    private func box(_ text: String, _ size: TextSize = .pt24) -> CGSize {
        TextLayout.boxSize(of: text, size: size)
    }

    /// The height of a line of the font of `size`, the way TextKit would set it.
    private func lineHeight(_ size: TextSize) -> CGFloat {
        ceil(NSLayoutManager().defaultLineHeight(for: TextLayout.font(for: size)))
    }

    // MARK: Font and room

    @Test(
        "the font is the system font, semibold, of the size in points", arguments: TextSize.allCases
    )
    func font(size: TextSize) {
        let font = TextLayout.font(for: size)
        #expect(font == NSFont.systemFont(ofSize: size.points, weight: .semibold), "\(size)")
        #expect(font.pointSize == size.points)
    }

    @Test("the room round the words and the roundness of a background follow the table")
    func roomAndRoundness() {
        // 30% and 15% of the size for the room, 20% for the corners, each in whole points.
        let table: [(TextSize, horizontal: CGFloat, vertical: CGFloat, radius: CGFloat)] = [
            (.pt12, 4, 2, 2), (.pt16, 5, 2, 3), (.pt24, 7, 4, 5), (.pt36, 11, 5, 7),
            (.pt48, 14, 7, 10), (.pt60, 18, 9, 12), (.pt72, 22, 11, 14), (.pt96, 29, 14, 19),
        ]
        #expect(table.map(\.0) == TextSize.allCases)
        for (size, horizontal, vertical, radius) in table {
            #expect(
                TextLayout.padding(for: size) == CGSize(width: horizontal, height: vertical),
                "\(size)")
            #expect(TextLayout.cornerRadius(for: size) == radius, "\(size)")
        }
    }

    @Test("the words are the color, or on a background the color that reads on it")
    func colors() {
        for color in AnnotationColor.allCases {
            let plain = AnnotationStyle(color: color)
            let backed = AnnotationStyle(color: color, textBackground: .solid)
            #expect(TextLayout.textColor(of: plain) == color)
            #expect(TextLayout.textColor(of: backed) == color.textColorOnBackground)
        }
    }

    @Test("the words are set with the font and the color, and are always left aligned")
    func attributes() throws {
        let style = AnnotationStyle(color: .blue, textSize: .pt36, textBackground: .solid)
        let attributes = TextLayout.attributes(for: style)
        #expect(attributes[.font] as? NSFont == TextLayout.font(for: .pt36))

        let color = try #require(attributes[.foregroundColor] as? NSColor)
        let white = try #require(color.usingColorSpace(.sRGB))
        #expect(white.redComponent == 1 && white.greenComponent == 1 && white.blueComponent == 1)

        // Text that runs right to left would be set at the far right of a container this wide.
        let paragraph = try #require(attributes[.paragraphStyle] as? NSParagraphStyle)
        #expect(paragraph.alignment == .left)
    }

    @Test("the line width of the style has nothing to do with the words")
    func widthIsNotTheSize() {
        let thin = AnnotationStyle(width: .thin, textSize: .pt48)
        let thick = AnnotationStyle(width: .thick, textSize: .pt48)
        #expect(TextLayout.font(for: thin.textSize) == TextLayout.font(for: thick.textSize))
        #expect(
            TextLayout.annotation("Hi", at: .zero, style: thin, id: 1).box
                == TextLayout.annotation("Hi", at: .zero, style: thick, id: 1).box)
    }

    // MARK: The box

    @Test(
        "the box of one line is the words with the room round them", arguments: TextSize.allCases)
    func oneLine(size: TextSize) {
        let font = TextLayout.font(for: size)
        let padding = TextLayout.padding(for: size)
        let words = NSAttributedString(string: "Hello", attributes: [.font: font]).size()

        let boxed = box("Hello", size)
        #expect(abs(boxed.width - (ceil(words.width) + 2 * padding.width)) <= 1, "\(size)")
        #expect(boxed.height == lineHeight(size) + 2 * padding.height, "\(size)")
    }

    @Test("a longer word makes a wider box and each larger size makes a larger one")
    func growth() {
        #expect(box("Hello World").width > box("Hello").width)
        for (smaller, larger) in zip(TextSize.allCases, TextSize.allCases.dropFirst()) {
            #expect(box("Hello", smaller).width < box("Hello", larger).width, "\(larger)")
            #expect(box("Hello", smaller).height < box("Hello", larger).height, "\(larger)")
        }
    }

    @Test("lines are as wide as the longest and make the box one line higher each")
    func lines() {
        let one = box("Hello")
        let two = box("Hello\nWorld!")
        let three = box("Hello\nWorld!\nHi")
        #expect(two.width == max(box("Hello").width, box("World!").width))
        #expect(three.width == two.width)
        // A line is a line high; what the rounding adds is less than a point to a line.
        let line = lineHeight(.pt24)
        #expect(abs(two.height - (one.height + line)) <= 2)
        #expect(abs(three.height - (one.height + 2 * line)) <= 3)
    }

    @Test("a line break at the end makes room for the line that comes after it")
    func trailingLineBreak() {
        let line = lineHeight(.pt24)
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
        for size in TextSize.allCases {
            let padding = TextLayout.padding(for: size)
            let nothing = box("", size)
            #expect(nothing.width == 2 * padding.width, "\(size)")
            #expect(nothing.height == lineHeight(size) + 2 * padding.height, "\(size)")
            // Nothing is wider than the room, but a line break makes a second line.
            #expect(box("\n", size).height > nothing.height, "\(size)")
        }
    }

    @Test("Chinese, mixed words and emoji have a box too, and the box grows with them")
    func otherScripts() {
        let padding = TextLayout.padding(for: .pt24)
        let chinese = box("你好")
        let words = NSAttributedString(
            string: "你好", attributes: [.font: TextLayout.font(for: .pt24)])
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
        let padding = TextLayout.padding(for: .pt24)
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
