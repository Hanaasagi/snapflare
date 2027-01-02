import Foundation
import Testing

@testable import SnapFlare

/// What the editor remembers between windows (F-005, M10.3). These tests use a `UserDefaults`
/// suite of their own, never the real preferences of the app.
@MainActor
@Suite("EditorStyleMemory")
struct EditorStyleMemoryTests {
    /// A style in which every field is not the factory one.
    private static let changed = AnnotationStyle(
        color: .blue, width: .thick, textSize: .pt96, isFilled: true, effect: .blur,
        strength: .strong, dim: .strong)

    @Test("with nothing stored every tool has the factory style and the decoration is the standard")
    func nothingStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        let styles = memory.toolStyles()
        #expect(styles.count == AnnotationKind.allCases.count)
        for kind in AnnotationKind.allCases {
            #expect(styles[kind] == kind.standardStyle, "\(kind)")
        }
        #expect(memory.decoration() == DecorationStyle.standard)
    }

    // MARK: The tool of the last choice

    @Test("with nothing stored the tool is the arrow")
    func noToolStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        #expect(EditorStyleMemory(defaults: temporary.defaults).lastTool() == .arrow)
    }

    @Test(
        "a tool that was chosen is the one a memory made afterwards gives, for every tool but the crop and the watermark",
        arguments: EditorTool.allCases.filter { $0 != .crop && $0 != .watermark })
    func toolRoundTrip(tool: EditorTool) {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        EditorStyleMemory(defaults: temporary.defaults).setLastTool(tool)

        #expect(EditorStyleMemory(defaults: temporary.defaults).lastTool() == tool)
    }

    @Test("the crop is not remembered: what was remembered before it stays, and with none, nothing")
    func cropIsNotRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        memory.setLastTool(.crop)
        #expect(memory.lastTool() == .arrow)
        #expect(temporary.defaults.object(forKey: EditorStyleMemory.lastToolKey) == nil)

        memory.setLastTool(.spotlight)
        memory.setLastTool(.crop)
        #expect(memory.lastTool() == .spotlight)
    }

    @Test("what is stored that is not the name of a tool, or is the crop, is the arrow")
    func toolStoredWrong() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        for stored: Any in ["", "lasso", "crop", "Spotlight", " spotlight", 3, true, ["spotlight"]]
        {
            temporary.defaults.set(stored, forKey: EditorStyleMemory.lastToolKey)
            #expect(memory.lastTool() == .arrow, "\(stored)")
        }
        temporary.defaults.set("spotlight", forKey: EditorStyleMemory.lastToolKey)
        #expect(memory.lastTool() == .spotlight)
    }

    @Test("the tool is stored under a key of its own, as its name, and nothing else is written")
    func toolKey() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        EditorStyleMemory(defaults: temporary.defaults).setLastTool(.mosaic)

        #expect(EditorStyleMemory.lastToolKey == "editor.lastTool")
        #expect(temporary.defaults.string(forKey: "editor.lastTool") == "mosaic")
        let keys = temporary.defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix("editor.")
        }
        #expect(keys == ["editor.lastTool"])
    }

    @Test("the tools that draw are every kind but the region of the automatic mosaic")
    func kinds() {
        #expect(EditorStyleMemory.kinds.count == 10)
        #expect(!EditorStyleMemory.kinds.contains(.region))
        #expect(
            Set(EditorStyleMemory.kinds)
                == [
                    .arrow, .line, .rectangle, .ellipse, .pen, .highlight, .text, .step, .mosaic,
                    .spotlight,
                ])
    }

    @Test("a style that was stored comes back whole, for each tool, in a memory made afterwards")
    func roundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = EditorStyleMemory(defaults: temporary.defaults)
        for kind in EditorStyleMemory.kinds {
            first.setStyle(Self.changed, for: kind)
        }

        let second = EditorStyleMemory(defaults: temporary.defaults)
        for kind in EditorStyleMemory.kinds {
            #expect(second.style(for: kind) == Self.changed, "\(kind)")
            #expect(second.toolStyles()[kind] == Self.changed, "\(kind)")
        }
    }

    @Test("each field is stored on its own: changing one leaves the other six as they were")
    func eachField() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let factory = AnnotationStyle()
        var variants: [AnnotationStyle] = []
        var style = factory
        style.color = .purple
        variants.append(style)
        style = factory
        style.width = .thin
        variants.append(style)
        style = factory
        style.textSize = .pt12
        variants.append(style)
        style = factory
        style.isFilled = true
        variants.append(style)
        style = factory
        style.effect = .blur
        variants.append(style)
        style = factory
        style.strength = .weak
        variants.append(style)
        style = factory
        style.dim = .weak
        variants.append(style)

        for variant in variants {
            memory.setStyle(variant, for: .text)
            #expect(memory.style(for: .text) == variant, "\(variant)")
        }
    }

    @Test("only the tool that changed is written: the others have no key")
    func onlyTheChangedTool() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setStyle(Self.changed, for: .rectangle)

        #expect(
            temporary.defaults.object(forKey: EditorStyleMemory.key(for: .rectangle)) != nil)
        for kind in AnnotationKind.allCases where kind != .rectangle {
            #expect(
                temporary.defaults.object(forKey: EditorStyleMemory.key(for: kind)) == nil,
                "\(kind)")
        }
        #expect(temporary.defaults.object(forKey: EditorStyleMemory.decorationKey) == nil)
        #expect(memory.style(for: .ellipse) == AnnotationStyle())
    }

    @Test("a tool is stored under the key editor.style.<name>, as a plain dictionary")
    func storedForm() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setStyle(Self.changed, for: .spotlight)

        #expect(EditorStyleMemory.key(for: .spotlight) == "editor.style.spotlight")
        let stored = temporary.defaults.dictionary(forKey: "editor.style.spotlight")
        #expect(stored?["color"] as? String == "blue")
        #expect(stored?["width"] as? String == "thick")
        #expect(stored?["textSize"] as? Int == 96)
        #expect(stored?["filled"] as? Bool == true)
        #expect(stored?["effect"] as? String == "blur")
        #expect(stored?["strength"] as? Int == 80)
        #expect(stored?["dim"] as? Int == 75)
    }

    @Test(
        "the region of the automatic mosaic is not remembered, and what is stored for it is not read"
    )
    func regionIsNotRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setStyle(Self.changed, for: .region)
        #expect(temporary.defaults.object(forKey: EditorStyleMemory.key(for: .region)) == nil)

        temporary.defaults.set(
            EditorStyleMemory.stored(Self.changed), forKey: EditorStyleMemory.key(for: .region))
        #expect(memory.style(for: .region) == AnnotationStyle())
        #expect(memory.toolStyles()[.region] == AnnotationStyle())
    }

    @Test(
        "a field that is missing, of the wrong type or unknown is the factory value, and the others stay"
    )
    func badFields() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        temporary.defaults.set(
            [
                "color": "pink",  // Not a color the editor has.
                "width": "thick",
                "textSize": 17,  // Not one of the eight sizes.
                "filled": "yes",  // Not a boolean.
                "effect": 3,  // Not a name.
                // "strength" is missing.
                "dim": "strong",  // The word of before the sliders (M10.8): not a number.
            ] as [String: Any], forKey: EditorStyleMemory.key(for: .mosaic))

        let style = memory.style(for: .mosaic)
        #expect(style.color == .red)
        #expect(style.width == .thick)
        #expect(style.textSize == .pt24)
        #expect(style.isFilled == false)
        #expect(style.effect == .pixelate)
        #expect(style.strength == .medium)
        #expect(style.dim == .medium)
    }

    @Test("the strength and the dim are stored as whole percentages and come back as they were")
    func percentages() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        var style = AnnotationStyle()
        style.strength = MosaicStrength(percent: 63)
        style.dim = SpotlightDim(percent: 17)

        memory.setStyle(style, for: .mosaic)

        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.key(for: .mosaic))
        #expect(stored?["strength"] as? Int == 63)
        #expect(stored?["dim"] as? Int == 17)
        #expect(memory.style(for: .mosaic).strength.percent == 63)
        #expect(memory.style(for: .mosaic).dim.percent == 17)
        // The two ends of each range are allowed.
        style.strength = MosaicStrength(percent: 100)
        style.dim = SpotlightDim(percent: 10)
        memory.setStyle(style, for: .mosaic)
        #expect(memory.style(for: .mosaic) == style)
    }

    @Test("a percentage out of range, not whole, or a word is the factory value, not the nearest")
    func badPercentages() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        // Just outside each range, far outside it, a fraction, the words of before the sliders,
        // and a boolean, which is a number to the defaults.
        let strengths: [Any] = [24, 101, 0, -5, 5000, 50.5, "weak", "medium", true]
        let dims: [Any] = [9, 91, 0, -5, 5000, 55.5, "weak", "strong", true]

        for (strength, dim) in zip(strengths, dims) {
            temporary.defaults.set(
                ["strength": strength, "dim": dim, "color": "blue"] as [String: Any],
                forKey: EditorStyleMemory.key(for: .mosaic))

            let style = memory.style(for: .mosaic)
            #expect(style.strength == AnnotationStyle().strength, "\(strength)")
            #expect(style.dim == AnnotationStyle().dim, "\(dim)")
            // The field next to them is kept.
            #expect(style.color == .blue)
        }
    }

    @Test(
        "a tool whose stored value is not a dictionary, or is an empty one, has the factory style"
    )
    func notADictionary() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        temporary.defaults.set("red", forKey: EditorStyleMemory.key(for: .arrow))
        temporary.defaults.set(7, forKey: EditorStyleMemory.key(for: .line))
        temporary.defaults.set(
            [Any]() as [Any], forKey: EditorStyleMemory.key(for: .rectangle))
        temporary.defaults.set(
            [String: Any](), forKey: EditorStyleMemory.key(for: .ellipse))
        temporary.defaults.set(
            EditorStyleMemory.stored(Self.changed), forKey: EditorStyleMemory.key(for: .pen))

        for kind: AnnotationKind in [.arrow, .line, .rectangle, .ellipse] {
            #expect(memory.style(for: kind) == AnnotationStyle(), "\(kind)")
        }
        #expect(memory.style(for: .pen) == Self.changed)
    }

    @Test("the decoration comes back whole, and a bad field is only that field")
    func decoration() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let style = DecorationStyle(
            background: .solid(.charcoal), margin: 100, cornerRadius: 20, shadow: 70)

        memory.setDecoration(style)

        #expect(EditorStyleMemory(defaults: temporary.defaults).decoration() == style)
        let stored = temporary.defaults.dictionary(forKey: "editor.decoration")
        #expect(stored?["background"] as? String == "solid.charcoal")
        #expect(stored?["margin"] as? Int == 100)
        #expect(stored?["cornerRadius"] as? Int == 20)
        #expect(stored?["shadow"] as? Int == 70)
        #expect(stored?.count == 4)  // Whether the decoration is on is not remembered.
    }

    @Test("every background is stored and comes back")
    func everyBackground() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        for background in DecorationBackground.all {
            memory.setDecoration(DecorationStyle(background: background))
            #expect(memory.decoration().background == background, "\(background)")
        }
    }

    @Test("a color of the user's own is stored with its digits, and comes back with the background")
    func customColorStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let plum = DecorationColor(120, 40, 140)

        memory.setDecoration(DecorationStyle(background: .custom(plum), margin: 30))

        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey)
        #expect(stored?["background"] as? String == "custom.78288c")
        #expect(stored?["customColor"] as? String == "78288c")
        #expect(stored?.count == 5)
        let back = EditorStyleMemory(defaults: temporary.defaults).decoration()
        #expect(back.background == .custom(plum))
        #expect(back.customColor == plum)
        #expect(back.margin == 30)
    }

    @Test("a color that was chosen and left for another background is kept for the swatch")
    func customColorKept() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let plum = DecorationColor(120, 40, 140)
        var style = DecorationStyle()
        style.background = .custom(plum)
        style.background = .solid(.blue)

        memory.setDecoration(style)

        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey)
        #expect(stored?["background"] as? String == "solid.blue")
        #expect(stored?["customColor"] as? String == "78288c")
        let back = EditorStyleMemory(defaults: temporary.defaults).decoration()
        #expect(back.background == .solid(.blue))
        #expect(back.customColor == plum)
        #expect(back == style)
    }

    @Test("a stored color that is no color is none, and the other fields are as they were")
    func badCustomColor() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let bad: [Any] = [
            "", "78288C", "xyz", "78288", "78288cc", "#78288c", "+78288", 5, 1.5, true, ["78288c"],
        ]
        for value in bad {
            temporary.defaults.set(
                ["background": "solid.green", "margin": 20, "customColor": value] as [String: Any],
                forKey: EditorStyleMemory.decorationKey)
            let style = memory.decoration()
            #expect(style.customColor == nil, "\(value)")
            #expect(style.background == .solid(.green), "\(value)")
            #expect(style.margin == 20, "\(value)")
        }
    }

    @Test("a custom background that has no stored color has the color of its name")
    func customWithoutAStoredColor() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        temporary.defaults.set(
            ["background": "custom.78288c"] as [String: Any],
            forKey: EditorStyleMemory.decorationKey)
        let style = memory.decoration()
        #expect(style.background == .custom(DecorationColor(120, 40, 140)))
        #expect(style.customColor == DecorationColor(120, 40, 140))
    }

    @Test(
        "a custom background with a name that is no color is the factory one, and the color stays")
    func badCustomName() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        for name in ["custom.zzzzzz", "custom.78288C", "custom.", "custom"] {
            temporary.defaults.set(
                ["background": name, "customColor": "78288c"] as [String: Any],
                forKey: EditorStyleMemory.decorationKey)
            let style = memory.decoration()
            #expect(style.background == .gradient(.indigo), "\(name)")
            #expect(style.customColor == DecorationColor(120, 40, 140), "\(name)")
        }
    }

    @Test("a style that never had a color of its own comes back without one")
    func noCustomColor() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        memory.setDecoration(DecorationStyle(background: .solid(.blue)))
        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey)
        #expect(stored?["customColor"] == nil)
        #expect(memory.decoration().customColor == nil)
    }

    @Test(
        "a number of the decoration that is outside its range is the factory number, not the nearest"
    )
    func badDecoration() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        temporary.defaults.set(
            [
                "background": "gradient.nowhere", "margin": 500, "cornerRadius": -4,
                "shadow": 55,
            ] as [String: Any], forKey: EditorStyleMemory.decorationKey)
        #expect(
            memory.decoration()
                == DecorationStyle(
                    background: .gradient(.indigo), margin: 48, cornerRadius: 12, shadow: 55))

        temporary.defaults.set(
            [
                "background": 4, "margin": "wide", "cornerRadius": 8.5,
            ] as [String: Any], forKey: EditorStyleMemory.decorationKey)
        #expect(
            memory.decoration()
                == DecorationStyle(
                    background: .gradient(.indigo), margin: 48, cornerRadius: 12, shadow: 40))

        temporary.defaults.set("none", forKey: EditorStyleMemory.decorationKey)
        #expect(memory.decoration() == DecorationStyle.standard)
    }

    @Test("the edges of the ranges are valid when stored")
    func edges() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        for style in [
            DecorationStyle(margin: 0, cornerRadius: 0, shadow: 0),
            DecorationStyle(margin: 160, cornerRadius: 32, shadow: 100),
        ] {
            memory.setDecoration(style)
            #expect(memory.decoration() == style)
        }
    }

    // MARK: The picture of the user's own, and its folder

    @Test("the picture as the background is stored by its name, and comes back with the rest")
    func customImageBackground() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setDecoration(DecorationStyle(background: .customImage, margin: 30))

        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey)
        #expect(stored?["background"] as? String == "customImage")
        #expect(stored?.count == 4)
        let back = EditorStyleMemory(defaults: temporary.defaults).decoration()
        #expect(back.background == .customImage)
        #expect(back.margin == 30)
    }

    @Test("with nothing stored there is no folder and no picture")
    func noFolder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        #expect(memory.customImageFolder() == nil)
        #expect(memory.customImage == nil)
    }

    @Test("the folder of the last picture is stored as its path, and comes back in a later memory")
    func folderRoundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        // The folder need not be there: it is not looked at.
        let folder = URL(fileURLWithPath: "/tmp/snapflare-pictures/holiday", isDirectory: true)

        EditorStyleMemory(defaults: temporary.defaults).setCustomImageFolder(folder)

        let back = EditorStyleMemory(defaults: temporary.defaults).customImageFolder()
        #expect(back == folder)
        #expect(back?.path == "/tmp/snapflare-pictures/holiday")
        #expect(
            temporary.defaults.string(forKey: EditorStyleMemory.customImageFolderKey)
                == "/tmp/snapflare-pictures/holiday")
        #expect(EditorStyleMemory.customImageFolderKey == "editor.customImageFolder")
    }

    @Test("a folder that is chosen later replaces the one before")
    func laterFolder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setCustomImageFolder(URL(fileURLWithPath: "/tmp/one", isDirectory: true))
        memory.setCustomImageFolder(URL(fileURLWithPath: "/tmp/two", isDirectory: true))

        #expect(memory.customImageFolder() == URL(fileURLWithPath: "/tmp/two", isDirectory: true))
    }

    @Test("what is stored for the folder is a folder only when it is the path of one")
    func folderIsCheckedWhenRead() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let values: [Any] = [
            "", "pictures", "relative/dir", "./dir", "~/Pictures", "file:///tmp/a", " /tmp", 42,
            true, ["/tmp"], ["path": "/tmp"],
        ]
        for value in values {
            temporary.defaults.set(value, forKey: EditorStyleMemory.customImageFolderKey)

            #expect(memory.customImageFolder() == nil, "\(value)")
        }
        temporary.defaults.set("/tmp/ok", forKey: EditorStyleMemory.customImageFolderKey)
        #expect(memory.customImageFolder() == URL(fileURLWithPath: "/tmp/ok", isDirectory: true))
    }

    @Test("a URL that is not a file is not a folder, and leaves the one that was remembered")
    func notAFileFolder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let folder = URL(fileURLWithPath: "/tmp/kept", isDirectory: true)
        memory.setCustomImageFolder(folder)

        memory.setCustomImageFolder(URL(string: "https://example.com/pictures")!)

        #expect(memory.customImageFolder() == folder)
    }

    @Test("the folder is stored alone: the decoration and the tools are not written with it")
    func folderIsWrittenAlone() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        memory.setCustomImageFolder(URL(fileURLWithPath: "/tmp/alone", isDirectory: true))

        let keys = temporary.defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix("editor.")
        }
        #expect(Set(keys) == [EditorStyleMemory.customImageFolderKey])
        #expect(memory.decoration() == DecorationStyle.standard)
    }

    @Test("the picture is kept in memory only: a memory made afterwards has none")
    func pictureIsInMemoryOnly() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let picture = TestImages.flat(width: 8, height: 8, red: 1, green: 0, blue: 0)

        memory.customImage = picture

        #expect(memory.customImage === picture)
        #expect(EditorStyleMemory(defaults: temporary.defaults).customImage == nil)
        #expect(
            temporary.defaults.dictionaryRepresentation().keys.filter {
                $0.hasPrefix("editor.")
            }.isEmpty)
    }

    @Test("the memory of the app is one, which every window is given")
    func sharedMemory() {
        #expect(EditorStyleMemory.shared === EditorStyleMemory.shared)
    }
}
