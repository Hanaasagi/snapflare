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

    @Test("the three widths are 2, 4 and 8 image points")
    func widths() {
        #expect(AnnotationWidth.allCases == [.thin, .medium, .thick])
        #expect(AnnotationWidth.allCases.map(\.points) == [2, 4, 8])
    }

    @Test("a new style is red, medium and not filled")
    func defaultStyle() {
        let style = AnnotationStyle()
        #expect(style.color == .red)
        #expect(style.width == .medium)
        #expect(!style.isFilled)
    }

    @Test("the kinds of M3.1 are the arrow, the rectangle and the ellipse")
    func kinds() {
        #expect(AnnotationKind.allCases == [.arrow, .rectangle, .ellipse])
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
