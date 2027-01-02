import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@Suite("Annotation")
struct AnnotationTests {
    @Test("the palette has eight colors, in the order the bar shows them")
    func palette() {
        #expect(
            AnnotationColor.allCases == [
                .red, .orange, .yellow, .green, .blue, .purple, .black, .white,
            ])
        // Every color is a different color, so no swatch hides another.
        let distinct = Set(AnnotationColor.allCases.map { "\($0.rgb)" })
        #expect(distinct.count == 8)
    }

    @Test("each color has the components of its name, as sRGB between 0 and 1")
    func colorComponents() {
        let red = AnnotationColor.red.rgb
        #expect(red.red == 1)
        #expect(abs(red.green - 59.0 / 255) < 1e-12)
        #expect(abs(red.blue - 48.0 / 255) < 1e-12)

        #expect(AnnotationColor.black.rgb == AnnotationRGB(0, 0, 0))
        #expect(AnnotationColor.white.rgb == AnnotationRGB(255, 255, 255))
        for color in AnnotationColor.allCases {
            let rgb = color.rgb
            #expect((0...1).contains(rgb.red) && (0...1).contains(rgb.green))
            #expect((0...1).contains(rgb.blue))
        }
    }

    @Test(
        "a line is 2, 4 or 8 image points wide, and the brush of a mosaic 16, 28 or 48"
    )
    func widths() {
        #expect(AnnotationWidth.allCases == [.thin, .medium, .thick])
        for kind in AnnotationKind.allCases
        where kind != .mosaic && kind != .step && kind != .highlight {
            #expect(AnnotationWidth.allCases.map { $0.points(for: kind) } == [2, 4, 8], "\(kind)")
        }
        #expect(AnnotationWidth.allCases.map { $0.points(for: .mosaic) } == [16, 28, 48])
    }

    @Test(
        "a new style is red, medium, not filled, a mosaic of pixels at medium strength, and a medium dim"
    )
    func defaultStyle() {
        let style = AnnotationStyle()
        #expect(style.color == .red)
        #expect(style.width == .medium)
        #expect(!style.isFilled)
        #expect(style.effect == .pixelate)
        #expect(style.strength == .medium)
        #expect(style.dim == .medium)
    }

    @Test(
        "the kinds are the arrow, the line, the rectangle, the ellipse, the pen, the highlighter, the text, the step, the mosaic, the region and the spotlight"
    )
    func kinds() {
        #expect(
            AnnotationKind.allCases == [
                .arrow, .line, .rectangle, .ellipse, .pen, .highlight, .text, .step, .mosaic,
                .region, .spotlight,
            ])
    }

    @Test(
        "a stroke is a pen, a highlighter or a mosaic, and each kind uses some of the style and not the rest"
    )
    func whatAKindUses() {
        let kinds = AnnotationKind.allCases
        #expect(kinds.filter(\.isStroke) == [.pen, .highlight, .mosaic])
        // A mosaic and a region are the picture under them, and a spotlight is black and white.
        #expect(
            kinds.filter(\.usesColor)
                == [.arrow, .line, .rectangle, .ellipse, .pen, .highlight, .text, .step])
        // A text has a background where a shape has a fill, which is the same switch of the style.
        #expect(kinds.filter(\.canFill) == [.rectangle, .ellipse])
        #expect(kinds.filter(\.hasBackground) == [.text])
        // A region of the automatic mosaic has an effect and a strength like a mosaic, and no brush.
        #expect(kinds.filter(\.usesEffect) == [.mosaic, .region])
        // The dim is the spotlight's, and the spotlight has nothing else of the style.
        #expect(kinds.filter(\.usesDim) == [.spotlight])
        #expect(kinds.filter(\.usesStepSize) == [.step])
        // The band of a highlighter is a width of its own, not the width of a line (M12.7).
        #expect(kinds.filter(\.usesHighlightWidth) == [.highlight])
        #expect(kinds.filter(\.usesWidth).contains(.highlight) == false)
    }

    @Test("the text on a background is white on the dark colors and black on the light ones")
    func textColorOnBackground() {
        // The table of F-005, written out.
        let table: [AnnotationColor: AnnotationColor] = [
            .red: .white, .orange: .black, .yellow: .black, .green: .black, .blue: .white,
            .purple: .white, .black: .white, .white: .black,
        ]
        for color in AnnotationColor.allCases {
            #expect(color.textColorOnBackground == table[color], "\(color)")
        }
    }

    @Test("the table of text colors is what the brightness of the background says")
    func textColorFollowsTheBrightness() {
        for color in AnnotationColor.allCases {
            let rgb = color.rgb
            let brightness = 0.299 * rgb.red + 0.587 * rgb.green + 0.114 * rgb.blue
            #expect(
                color.textColorOnBackground == (brightness >= 0.5 ? .black : .white),
                "\(color) has a brightness of \(brightness)")
        }
    }

    @Test("an annotation is told apart by its id, and is equal to a copy of itself")
    func identity() {
        let arrow = Annotation(
            id: 7, kind: .arrow, start: CGPoint(x: 1, y: 2), end: CGPoint(x: 30, y: 40),
            style: AnnotationStyle())
        var moved = arrow
        moved.end = CGPoint(x: 31, y: 40)

        #expect(arrow.id == 7)
        #expect(arrow == arrow)
        #expect(arrow != moved)
        #expect(arrow.id == moved.id)
    }

    @Test("an annotation has no points unless it is a stroke, and its points are part of it")
    func points() {
        let points = [CGPoint(x: 1, y: 2), CGPoint(x: 5, y: 6), CGPoint(x: 30, y: 40)]
        let arrow = Annotation(
            id: 7, kind: .arrow, start: points[0], end: points[2], style: AnnotationStyle())
        #expect(arrow.points.isEmpty)

        let pen = Annotation(
            id: 8, kind: .pen, start: points[0], end: points[2], points: points,
            style: AnnotationStyle())
        var other = pen
        other.points[1] = CGPoint(x: 5, y: 7)
        #expect(pen != other)
    }

    @Test("a text says nothing until it is given words, and the others never do")
    func text() {
        let arrow = Annotation(
            id: 1, kind: .arrow, start: .zero, end: CGPoint(x: 30, y: 40), style: AnnotationStyle())
        #expect(arrow.text.isEmpty)

        let note = Annotation(
            id: 2, kind: .text, start: CGPoint(x: 5, y: 6), end: CGPoint(x: 80, y: 40),
            text: "Hello\nWorld", style: AnnotationStyle())
        var other = note
        other.text = "Hello\nWorld!"
        #expect(note != other)
        #expect(note.text == "Hello\nWorld")
    }

    @Test("a copy of a text under another identity has the same words")
    func textWithAnotherIdentity() {
        let note = Annotation(
            id: 2, kind: .text, start: CGPoint(x: 5, y: 6), end: CGPoint(x: 80, y: 40),
            text: "Hello", style: AnnotationStyle(color: .blue, width: .thick, isFilled: true))
        let copy = note.with(id: 9)
        #expect(copy.id == 9)
        #expect(copy.text == "Hello")
        #expect(copy.kind == .text)
        #expect(copy.style == note.style)
        #expect(copy.with(id: 2) == note)
    }

    @Test("an annotation under another identity is the same in everything else")
    func withAnotherIdentity() {
        let points = [CGPoint(x: 1, y: 2), CGPoint(x: 5, y: 6), CGPoint(x: 30, y: 40)]
        let style = AnnotationStyle(
            color: .blue, width: .thick, isFilled: false, effect: .blur, strength: .strong)
        let mosaic = Annotation(
            id: 8, kind: .mosaic, start: points[0], end: points[2], points: points, style: style)

        let copy = mosaic.with(id: 21)
        #expect(copy.id == 21)
        #expect(copy.kind == .mosaic)
        #expect(copy.start == points[0] && copy.end == points[2])
        #expect(copy.points == points)
        #expect(copy.style == style)
        #expect(copy != mosaic)
        #expect(copy.with(id: 8) == mosaic)
    }

    @Test("every color, width and kind has its name in the catalog, in both languages")
    func namesAreInTheCatalog() throws {
        let languages = ["en", "zh-Hans"]
        for language in languages {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            var keys = AnnotationColor.allCases.map { "editor.color.\($0.rawValue)" }
            keys += AnnotationWidth.allCases.map { "editor.width.\($0.rawValue)" }
            // The kinds a tool makes have a name on the bar; a region is made by the automatic
            // mosaic, and has no tool.
            keys += EditorTool.allCases.compactMap(\.kind).map { "editor.tool.\($0.rawValue)" }
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
            }
        }
    }

    @Test("a copy of an arrow keeps its bend (M11.11)")
    func copyKeepsBend() {
        var arrow = Annotation(
            id: 1, kind: .arrow, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 0),
            style: AnnotationStyle())
        arrow.bend = CGPoint(x: 50, y: 40)
        let copy = arrow.with(id: 7)
        #expect(copy.id == 7)
        #expect(copy.bend == CGPoint(x: 50, y: 40))
        #expect(copy.curve == arrow.curve)
        // A straight one stays straight.
        arrow.bend = nil
        #expect(arrow.with(id: 8).bend == nil)
    }
}
