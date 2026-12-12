import Testing

@testable import SnapFlare

/// What a decoration is made of (F-005, M10.3): a background, a margin, a corner radius and a
/// shadow. The numbers are whole and stay inside their ranges.
@Suite("Decoration")
struct DecorationTests {
    @Test("a style that nothing has changed is the first gradient, 48, 12 and 40")
    func standard() {
        let style = DecorationStyle()
        #expect(style == DecorationStyle.standard)
        #expect(style.background == .gradient(.indigo))
        #expect(style.background == DecorationBackground.standard)
        #expect(style.margin == 48)
        #expect(style.cornerRadius == 12)
        #expect(style.shadow == 40)
    }

    @Test("the margin is 0 to 160, the corners 0 to 32 and the shadow 0 to 100")
    func ranges() {
        #expect(DecorationStyle.marginRange == 0...160)
        #expect(DecorationStyle.cornerRadiusRange == 0...32)
        #expect(DecorationStyle.shadowRange == 0...100)
    }

    @Test("a number outside its range is brought to the nearest one inside, when made")
    func clampedWhenMade() {
        let low = DecorationStyle(margin: -5, cornerRadius: -1, shadow: -100)
        #expect([low.margin, low.cornerRadius, low.shadow] == [0, 0, 0])
        let high = DecorationStyle(margin: 161, cornerRadius: 33, shadow: 101)
        #expect([high.margin, high.cornerRadius, high.shadow] == [160, 32, 100])
        let edge = DecorationStyle(margin: 160, cornerRadius: 32, shadow: 100)
        #expect([edge.margin, edge.cornerRadius, edge.shadow] == [160, 32, 100])
        let zero = DecorationStyle(margin: 0, cornerRadius: 0, shadow: 0)
        #expect([zero.margin, zero.cornerRadius, zero.shadow] == [0, 0, 0])
    }

    @Test("a number outside its range is brought to the nearest one inside, when set")
    func clampedWhenSet() {
        var style = DecorationStyle()
        style.margin = 1000
        style.cornerRadius = -3
        style.shadow = 250
        #expect([style.margin, style.cornerRadius, style.shadow] == [160, 0, 100])
        style.margin = -1
        style.cornerRadius = 40
        style.shadow = -1
        #expect([style.margin, style.cornerRadius, style.shadow] == [0, 32, 0])
        style.margin = 70
        style.cornerRadius = 20
        style.shadow = 15
        #expect([style.margin, style.cornerRadius, style.shadow] == [70, 20, 15])
    }

    @Test("a style is equal to another only when the background and all three numbers are")
    func equality() {
        let base = DecorationStyle()
        #expect(base == DecorationStyle())
        #expect(base != DecorationStyle(background: .wallpaper))
        #expect(base != DecorationStyle(margin: 49))
        #expect(base != DecorationStyle(cornerRadius: 13))
        #expect(base != DecorationStyle(shadow: 41))
    }

    @Test("there are sixteen backgrounds: nothing, six colors, eight gradients, the wallpaper")
    func backgrounds() {
        let all = DecorationBackground.all
        #expect(all.count == 16)
        #expect(all.first == .transparent)
        #expect(all.last == .wallpaper)
        #expect(Array(all[1...6]) == DecorationSolid.allCases.map { .solid($0) })
        #expect(Array(all[7...14]) == DecorationGradient.allCases.map { .gradient($0) })
        #expect(Set(all).count == 16)
    }

    @Test("every background has a name of its own, and the name gives the background back")
    func names() {
        let names = DecorationBackground.all.map(\.name)
        #expect(Set(names).count == names.count)
        for background in DecorationBackground.all {
            #expect(DecorationBackground(name: background.name) == background, "\(background)")
        }
        #expect(
            names == [
                "none", "solid.white", "solid.silver", "solid.charcoal", "solid.blue",
                "solid.orange", "solid.green", "gradient.indigo", "gradient.rose",
                "gradient.aqua", "gradient.sunset", "gradient.midnight", "gradient.lime",
                "gradient.lavender", "gradient.graphite", "wallpaper",
            ])
    }

    @Test("a name that no background has gives none")
    func unknownNames() {
        for name in ["", "None", "solid", "solid.pink", "gradient.", "gradient.indigo ", "photo"] {
            #expect(DecorationBackground(name: name) == nil, "\(name)")
        }
    }

    @Test("the six colors and the eight gradients are the ones of the prototype")
    func colors() {
        #expect(DecorationSolid.allCases.count == 6)
        #expect(DecorationSolid.white.rgb == AnnotationRGB(255, 255, 255))
        #expect(DecorationSolid.silver.rgb == AnnotationRGB(233, 233, 238))
        #expect(DecorationSolid.charcoal.rgb == AnnotationRGB(43, 43, 47))
        #expect(DecorationSolid.blue.rgb == AnnotationRGB(10, 122, 255))
        #expect(DecorationSolid.orange.rgb == AnnotationRGB(255, 159, 10))
        #expect(DecorationSolid.green.rgb == AnnotationRGB(48, 178, 90))
        #expect(DecorationGradient.allCases.count == 8)
        let indigo = DecorationGradient.indigo.colors
        #expect(indigo.start == AnnotationRGB(91, 141, 239))
        #expect(indigo.end == AnnotationRGB(122, 90, 248))
        let graphite = DecorationGradient.graphite.colors
        #expect(graphite.start == AnnotationRGB(107, 114, 128))
        #expect(graphite.end == AnnotationRGB(31, 41, 55))
    }

    @Test("no two colors, and no two gradients, are alike")
    func distinct() {
        let solids = DecorationSolid.allCases.map(\.rgb)
        for (index, color) in solids.enumerated() {
            #expect(!solids[(index + 1)...].contains(color), "\(index)")
        }
        let gradients = DecorationGradient.allCases.map(\.colors)
        for (index, gradient) in gradients.enumerated() {
            #expect(gradient.start != gradient.end, "\(index)")
            for other in gradients[(index + 1)...] {
                #expect(gradient.start != other.start || gradient.end != other.end, "\(index)")
            }
        }
    }
}
