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

    // MARK: A color of the user's own

    @Test(
        "a color is whole numbers of red, green and blue, and a number outside is the nearest end")
    func colorMade() {
        let teal = DecorationColor(20, 184, 166)
        #expect([teal.red, teal.green, teal.blue] == [20, 184, 166])
        let low = DecorationColor(-1, -300, Int.min)
        #expect([low.red, low.green, low.blue] == [0, 0, 0])
        let high = DecorationColor(256, 1_000, Int.max)
        #expect([high.red, high.green, high.blue] == [255, 255, 255])
        let edges = DecorationColor(0, 255, 128)
        #expect([edges.red, edges.green, edges.blue] == [0, 255, 128])
        #expect(DecorationColor.standard == DecorationColor(0x14, 0xB8, 0xA6))
        #expect(DecorationColor.standard.rgb == AnnotationRGB(20, 184, 166))
    }

    @Test("numbers from 0 to 1 are taken to the nearest of the 256, and a bad number is an end")
    func colorFromFractions() {
        #expect(DecorationColor(red: 0, green: 0.5, blue: 1) == DecorationColor(0, 128, 255))
        #expect(DecorationColor(red: 0.2, green: 0.4, blue: 0.6) == DecorationColor(51, 102, 153))
        #expect(DecorationColor(red: -0.2, green: 1.7, blue: .nan) == DecorationColor(0, 255, 0))
        #expect(
            DecorationColor(red: .infinity, green: -.infinity, blue: 1e-9)
                == DecorationColor(255, 0, 0))
        // Every one of the 256 is what a number of the color panel for it comes back as.
        for value in 0...255 {
            let color = DecorationColor(
                red: Double(value) / 255, green: Double(value) / 255, blue: Double(value) / 255)
            #expect(color == DecorationColor(value, value, value), "\(value)")
        }
    }

    @Test("a color is the six digits of its hex in small letters, and the digits give it back")
    func colorHex() {
        #expect(DecorationColor.standard.hex == "14b8a6")
        #expect(DecorationColor(0, 0, 0).hex == "000000")
        #expect(DecorationColor(255, 255, 255).hex == "ffffff")
        #expect(DecorationColor(1, 16, 171).hex == "0110ab")
        for value in 0...255 {
            let color = DecorationColor(value, 255 - value, value / 2)
            #expect(color.hex.count == 6, "\(value)")
            #expect(DecorationColor(hex: color.hex) == color, "\(value)")
        }
        #expect(DecorationColor(hex: "0110ab") == DecorationColor(1, 16, 171))
    }

    @Test("digits that are not six of 0 to 9 and a to f are no color")
    func colorHexRejected() {
        let notColors = [
            "", "14b8a", "14b8a66", "14B8A6", "ABCDEF", "14b8aG", "zzzzzz", "#14b8a6", " 14b8a6",
            "14b8a6 ", "14b8a6\n", "+14b8a", "-14b8a", "14b8 6", "0x14b8", "ééé", "１４ｂ８ａ６",
        ]
        for text in notColors {
            #expect(DecorationColor(hex: text) == nil, "\(text)")
        }
    }

    @Test("a color is light when a black mark reads better on it, by how light the eye sees it")
    func colorLight() {
        let light = [
            DecorationColor(255, 255, 255), DecorationColor(233, 233, 238),
            DecorationColor(255, 255, 0), DecorationColor(0, 255, 255),
            DecorationColor(255, 159, 10), DecorationColor(155, 155, 155),
        ]
        for color in light {
            #expect(color.isLight, "\(color.hex)")
        }
        let dark = [
            DecorationColor(0, 0, 0), DecorationColor(43, 43, 47), DecorationColor(10, 122, 255),
            DecorationColor(255, 0, 0), DecorationColor(0, 255, 0), DecorationColor(0, 0, 255),
            DecorationColor(255, 0, 255), DecorationColor(48, 178, 90), DecorationColor.standard,
            DecorationColor(151, 151, 151),
        ]
        for color in dark {
            #expect(!color.isLight, "\(color.hex)")
        }
    }

    @Test("a custom color is a background that has the name custom and its digits")
    func customBackground() {
        let background = DecorationBackground.custom(.standard)
        #expect(background.isCustom)
        #expect(background.name == "custom.14b8a6")
        #expect(DecorationBackground(name: "custom.14b8a6") == background)
        for color in [DecorationColor(0, 0, 0), DecorationColor(255, 255, 255), .standard] {
            let custom = DecorationBackground.custom(color)
            #expect(DecorationBackground(name: custom.name) == custom, "\(color.hex)")
        }
        // A custom color that looks like one of the six is still a color of the user's own.
        let white = DecorationBackground.custom(DecorationColor(255, 255, 255))
        #expect(white != .solid(.white))
        #expect(white.name == "custom.ffffff")
        #expect(DecorationBackground(name: "custom.ffffff") == white)
    }

    @Test("the choices that are the same for everyone have no custom color among them")
    func noCustomAmongTheChoices() {
        #expect(DecorationBackground.all.allSatisfy { !$0.isCustom })
        #expect(DecorationBackground.all.count == 16)
    }

    @Test("a name that is not custom and six digits gives no background")
    func unknownCustomNames() {
        let names = [
            "custom", "custom.", "custom.14b8a", "custom.14b8a66", "custom.14B8A6",
            "custom.#14b8a6", "Custom.14b8a6", "custom.14b8a6 ", "custom14b8a6", "solid.14b8a6",
            "custom.custom.14b8a6", "custom.gradient.indigo",
        ]
        for name in names {
            #expect(DecorationBackground(name: name) == nil, "\(name)")
        }
    }

    @Test("a style has no color of its own until a custom background is set, and keeps the last")
    func styleKeepsTheColor() {
        var style = DecorationStyle()
        #expect(style.customColor == nil)
        style.background = .solid(.blue)
        #expect(style.customColor == nil)

        style.background = .custom(DecorationColor(1, 2, 3))
        #expect(style.customColor == DecorationColor(1, 2, 3))
        // It stays when another background is chosen, for the custom swatch to bring back.
        style.background = .solid(.blue)
        #expect(style.customColor == DecorationColor(1, 2, 3))
        style.background = .transparent
        #expect(style.customColor == DecorationColor(1, 2, 3))
        style.background = .wallpaper
        #expect(style.customColor == DecorationColor(1, 2, 3))
        // And a second custom color is the one it keeps.
        style.background = .custom(DecorationColor(9, 8, 7))
        #expect(style.customColor == DecorationColor(9, 8, 7))
        style.background = .gradient(.rose)
        #expect(style.customColor == DecorationColor(9, 8, 7))
    }

    @Test("a style made with a custom background has its color, whatever color comes with it")
    func styleMadeWithCustom() {
        let own = DecorationStyle(
            background: .custom(DecorationColor(1, 2, 3)), customColor: DecorationColor(9, 9, 9))
        #expect(own.customColor == DecorationColor(1, 2, 3))
        let remembered = DecorationStyle(
            background: .solid(.blue), customColor: DecorationColor(9, 9, 9))
        #expect(remembered.background == .solid(.blue))
        #expect(remembered.customColor == DecorationColor(9, 9, 9))
        #expect(DecorationStyle().customColor == nil)
    }

    @Test("a style that has a color of its own is not equal to one that has none, or another")
    func equalityWithTheColor() {
        let base = DecorationStyle()
        #expect(base != DecorationStyle(customColor: DecorationColor(1, 2, 3)))
        #expect(
            DecorationStyle(customColor: DecorationColor(1, 2, 3))
                != DecorationStyle(customColor: DecorationColor(1, 2, 4)))
        #expect(
            DecorationStyle(customColor: DecorationColor(1, 2, 3))
                == DecorationStyle(customColor: DecorationColor(1, 2, 3)))
        #expect(
            DecorationStyle(background: .custom(DecorationColor(1, 2, 3)))
                != DecorationStyle(background: .custom(DecorationColor(1, 2, 4))))
    }

    // MARK: The picture of the user's own

    @Test("the picture of the user's own is a background with a name, and the name gives it back")
    func customImageName() {
        let background = DecorationBackground.customImage

        #expect(background.name == "customImage")
        #expect(DecorationBackground(name: "customImage") == background)
        #expect(background.isCustomImage)
        // It is not the color of the user's own, which has an answer of its own.
        #expect(!background.isCustom)
        #expect(!DecorationBackground.custom(.standard).isCustomImage)
        #expect(!DecorationBackground.wallpaper.isCustomImage)
    }

    @Test("a name that is not the picture's, though it looks like it, gives no background")
    func unknownCustomImageNames() {
        let names = [
            "customimage", "CustomImage", "customImage ", " customImage", "custom.image",
            "custom-image", "custom_image", "image", "customImage.png", "wallpaper.customImage",
        ]
        for name in names {
            #expect(DecorationBackground(name: name) == nil, "\(name)")
        }
    }

    @Test("the picture of the user's own is not among the choices that are the same for everyone")
    func customImageIsNotAmongTheChoices() {
        #expect(!DecorationBackground.all.contains(.customImage))
        #expect(DecorationBackground.all.count == 16)
        #expect(DecorationBackground.all.allSatisfy { !$0.isCustomImage })
    }

    @Test("with the picture chosen and none to draw, the background is the standard one")
    func customImageIsGone() {
        let style = DecorationStyle(background: .customImage)
        let picture = TestImages.flat(width: 8, height: 8, red: 1, green: 0, blue: 0)

        #expect(Decoration(style: style).background == .standard)
        #expect(Decoration(style: style, customImage: nil).background == .standard)
        #expect(Decoration(style: style, customImage: picture).background == .customImage)
        // The style is what it was: only what is drawn is the standard one.
        #expect(Decoration(style: style).style.background == .customImage)
    }

    @Test("the wallpaper is not the picture of the user's own, and neither stands in for the other")
    func twoPicturesAreTwoBackgrounds() {
        let picture = TestImages.flat(width: 8, height: 8, red: 1, green: 0, blue: 0)
        let wallpaper = TestImages.flat(width: 8, height: 8, red: 0, green: 0, blue: 1)
        let ownStyle = DecorationStyle(background: .customImage)
        let wallpaperStyle = DecorationStyle(background: .wallpaper)

        // The picture of the user's own is not drawn for the wallpaper, nor the wallpaper for it.
        #expect(Decoration(style: ownStyle, wallpaper: wallpaper).background == .standard)
        #expect(Decoration(style: wallpaperStyle, customImage: picture).background == .standard)
        #expect(
            Decoration(style: ownStyle, wallpaper: wallpaper, customImage: picture).background
                == .customImage)
        #expect(
            Decoration(style: wallpaperStyle, wallpaper: wallpaper, customImage: picture)
                .background == .wallpaper)
    }

    @Test("a picture is no use to a background that is not it")
    func pictureIsNoUseToOthers() {
        let picture = TestImages.flat(width: 8, height: 8, red: 1, green: 0, blue: 0)

        for background in DecorationBackground.all where background != .wallpaper {
            #expect(
                Decoration(
                    style: DecorationStyle(background: background), wallpaper: picture,
                    customImage: picture
                ).background == background, "\(background)")
        }
    }

    @Test("the picture leaves the color of the user's own as it was, and is not stored in a style")
    func customImageAndTheColor() {
        var style = DecorationStyle()
        style.background = .custom(DecorationColor(1, 2, 3))
        style.background = .customImage

        #expect(style.customColor == DecorationColor(1, 2, 3))
        #expect(style != DecorationStyle(customColor: DecorationColor(1, 2, 3)))
        #expect(DecorationStyle(background: .customImage) != DecorationStyle())
        #expect(DecorationStyle(background: .customImage).customColor == nil)
    }
}
