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

    @Test("a line is 2, 4 or 8 image points wide, and the brush of a mosaic 16, 28 or 48")
    func widths() {
        #expect(AnnotationWidth.allCases == [.thin, .medium, .thick])
        for kind in AnnotationKind.allCases where kind != .mosaic {
            #expect(AnnotationWidth.allCases.map { $0.points(for: kind) } == [2, 4, 8], "\(kind)")
        }
        #expect(AnnotationWidth.allCases.map { $0.points(for: .mosaic) } == [16, 28, 48])
    }

    @Test("a new style is red, medium, not filled, and a mosaic of pixels at medium strength")
    func defaultStyle() {
        let style = AnnotationStyle()
        #expect(style.color == .red)
        #expect(style.width == .medium)
        #expect(!style.isFilled)
        #expect(style.effect == .pixelate)
        #expect(style.strength == .medium)
    }

    @Test("the kinds are the arrow, the rectangle, the ellipse, the pen and the mosaic")
    func kinds() {
        #expect(AnnotationKind.allCases == [.arrow, .rectangle, .ellipse, .pen, .mosaic])
    }

    @Test("a stroke is a pen or a mosaic, and each kind uses some of the style and not the rest")
    func whatAKindUses() {
        let kinds = AnnotationKind.allCases
        #expect(kinds.filter(\.isStroke) == [.pen, .mosaic])
        #expect(kinds.filter(\.usesColor) == [.arrow, .rectangle, .ellipse, .pen])
        #expect(kinds.filter(\.canFill) == [.rectangle, .ellipse])
        #expect(kinds.filter(\.usesEffect) == [.mosaic])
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
            keys += AnnotationKind.allCases.map { "editor.tool.\($0.rawValue)" }
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
            }
        }
    }
}
