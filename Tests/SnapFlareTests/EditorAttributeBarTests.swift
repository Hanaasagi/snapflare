import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The row of the attributes after M10.8 (F-005, ADR-046): it has no word on it, its groups are
/// the ones of the kind and a divider is between each of them and the next, and a choice between
/// two things is two pictures. Measured and drawn without a window; how it looks is for the
/// Previews (L3).
@MainActor
@Suite("EditorAttributeBar")
struct EditorAttributeBarTests {
    private static let languages = ["en", "zh-Hans"]
    /// A group, a divider and a group: the twelve points on each side of the one of the divider.
    private static let betweenGroups: CGFloat = 12 + 1 + 12

    private func state(tool: EditorTool = .arrow) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        return state
    }

    /// A state in which a region of the automatic mosaic is selected.
    private func regionState() -> EditorState {
        let region = state()
        region.addAutoRegions([CGRect(x: 100, y: 100, width: 200, height: 100)])
        region.selectTool(.select)
        region.pointerDown(at: CGPoint(x: 200, y: 150))
        region.pointerUp(at: CGPoint(x: 200, y: 150), constrained: false)
        return region
    }

    private func ideal<Content: View>(_ view: Content, language: String = "en") -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    /// One state for each kind of annotation that has a row, and a name for it.
    private func everyKind() -> [(name: String, state: EditorState)] {
        [
            ("arrow", state(tool: .arrow)), ("line", state(tool: .line)),
            ("pen", state(tool: .pen)), ("highlight", state(tool: .highlight)),
            ("rectangle", state(tool: .rectangle)),
            ("ellipse", state(tool: .ellipse)), ("text", state(tool: .text)),
            ("step", state(tool: .step)),
            ("mosaic", state(tool: .mosaic)), ("spotlight", state(tool: .spotlight)),
            ("region", regionState()),
        ]
    }

    // MARK: The groups

    @Test("every kind has its groups, left to right: the card says nothing the kind cannot set")
    func groups() {
        let expected: [AnnotationKind: [AttributeGroup]] = [
            .arrow: [.color, .width, .arrowStyle], .line: [.color, .width],
            .pen: [.color, .width], .highlight: [.color, .highlightWidth],
            .rectangle: [.color, .width, .fill], .ellipse: [.color, .width, .fill],
            .text: [.color, .textSize, .background],
            .step: [.color, .stepSize],
            .mosaic: [.effect, .strength, .brush], .region: [.effect, .strength],
            .spotlight: [.dim],
        ]
        #expect(Set(expected.keys) == Set(AnnotationKind.allCases), "a kind has no groups here")
        for (kind, groups) in expected {
            #expect(kind.attributeGroups == groups, "\(kind)")
        }
    }

    @Test("a divider is between each group and the next, and the groups and dividers are all of it")
    func dividers() throws {
        for (name, state) in everyKind() {
            guard case .controls(let kind, let style) = state.attributes else {
                Issue.record("\(name) has no controls")
                continue
            }
            let bar = EditorAttributeBar(state: state)
            let groups = kind.attributeGroups
            let parts = groups.map {
                ideal(bar.controls(of: $0, kind: kind, style: style)).width
            }
            let expected = parts.reduce(0, +) + CGFloat(groups.count - 1) * Self.betweenGroups
            let whole = ideal(bar).width
            #expect(whole == expected, "\(name): \(whole) is not \(parts) and the dividers")
        }
    }

    @Test("the effect of a mosaic and its strength are two groups with a divider between them")
    func mosaicDivider() {
        let mosaic = state(tool: .mosaic)
        guard case .controls(let kind, let style) = mosaic.attributes else {
            Issue.record("the mosaic has no controls")
            return
        }
        let bar = EditorAttributeBar(state: mosaic)
        let effect = ideal(bar.controls(of: .effect, kind: kind, style: style)).width
        let strength = ideal(bar.controls(of: .strength, kind: kind, style: style)).width
        let brush = ideal(bar.controls(of: .brush, kind: kind, style: style)).width
        #expect(
            ideal(bar).width == effect + strength + brush + 2 * Self.betweenGroups,
            "the effect and the strength run into each other")
        // The region of the automatic mosaic has the first two, and no brush.
        let region = regionState()
        #expect(
            ideal(EditorAttributeBar(state: region)).width
                == effect + strength + Self.betweenGroups)
    }

    // MARK: No word

    @Test("a card is as wide in one language as in the other: there is no word on it")
    func noWords() {
        let backed = state(tool: .text)
        backed.setTextBackground(.solid)
        let solid = state(tool: .ellipse)
        solid.setFilled(true)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        let cases =
            everyKind() + [("text on a box", backed), ("solid ellipse", solid)]
            + [("blur", blur)]
        for (name, state) in cases {
            let english = ideal(AttributeLayerCard(state: state), language: "en")
            let chinese = ideal(AttributeLayerCard(state: state), language: "zh-Hans")
            #expect(english == chinese, "\(name): \(english) in English, \(chinese) in Chinese")
        }
    }

    @Test("the cards are as wide as the design says, in either language")
    func widthsOfTheCards() {
        // The numbers of the design, to within the few points that the type of the size menu
        // takes or gives from one system to the next. Neither language has a word on the card,
        // so one set of numbers is the width of both.
        let expected: [(name: String, state: EditorState, width: CGFloat)] = [
            ("arrow", state(tool: .arrow), 410), ("line", state(tool: .line), 327),
            ("pen", state(tool: .pen), 327), ("rectangle", state(tool: .rectangle), 410),
            ("ellipse", state(tool: .ellipse), 410), ("text", state(tool: .text), 411),
            ("mosaic", state(tool: .mosaic), 332), ("spotlight", state(tool: .spotlight), 156),
            ("region", regionState(), 219),
        ]
        for (name, state, width) in expected {
            for language in Self.languages {
                let actual = ideal(AttributeLayerCard(state: state), language: language).width
                #expect(abs(actual - width) <= 6, "\(name) in \(language): \(actual), not \(width)")
            }
        }
    }

    // MARK: Pictures for a choice

    @Test(
        "the fill of a shape is its outline and its solid partner, and a text's the T and the boxed T"
    )
    func fillPictures() {
        typealias Bar = EditorAttributeBar
        #expect(Bar.fillIcon(kind: .rectangle, isFilled: false) == .tool(.rectangle))
        #expect(Bar.fillIcon(kind: .rectangle, isFilled: true) == .solidRectangle)
        #expect(Bar.fillIcon(kind: .ellipse, isFilled: false) == .tool(.ellipse))
        #expect(Bar.fillIcon(kind: .ellipse, isFilled: true) == .solidEllipse)
        #expect(Bar.backgroundIcon(.none) == .tool(.text))
        #expect(Bar.backgroundIcon(.solid) == .boxedText)
        #expect(Bar.backgroundIcon(.callout) == .calloutText)
        #expect(TextBackground.allCases == [.none, .solid, .callout])
        #expect(TextBackground.callout.nameKey == "editor.background.callout")
    }

    @Test("the pixelate effect is blocks, and the blur is a feathered square")
    func effectPictures() {
        #expect(EditorAttributeBar.effectIcon(.pixelate) == .pixelate)
        #expect(EditorAttributeBar.effectIcon(.blur) == .blur)
    }

    @Test("what a picture is called is what it is, in the catalog, in both languages")
    func namesOfThePictures() throws {
        typealias Bar = EditorAttributeBar
        #expect(Bar.fillName(isFilled: false) == "editor.fill.hollow")
        #expect(Bar.fillName(isFilled: true) == "editor.fill.solid")
        #expect(TextBackground.none.nameKey == "editor.background.none")
        #expect(TextBackground.solid.nameKey == "editor.background.solid")

        var names = ["editor.fill.hollow", "editor.fill.solid"]
        names += TextBackground.allCases.map(\.nameKey)
        names += MosaicEffect.allCases.map { "editor.effect.\($0.rawValue)" }
        names += ["editor.attr.fill", "editor.attr.background", "editor.attr.effect"]
        names += ["editor.attr.color", "editor.attr.width", "editor.attr.brush"]
        names += ["editor.attr.size", "editor.attr.strength", "editor.attr.dim"]
        var texts: [String: Set<String>] = [:]
        for language in Self.languages {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for name in names {
                let text = bundle.localizedString(forKey: name, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(name) is missing for \(language)")
                texts[name, default: []].insert(text)
            }
        }
        // Words, so they are not the same in the two languages.
        #expect(texts["editor.fill.hollow"]?.count == 2)
        #expect(texts["editor.background.none"]?.count == 2)
    }

    // MARK: The widths and the brush

    /// How long the longest run of ink is across the middle of the button, and down it. The ink is
    /// gray, which is the color of the text at half its strength, so a pixel is ink when it is more
    /// than half as strong as the strongest one of the picture: where the edge of a shape is half in.
    private func ink(_ width: AnnotationWidth, _ shape: WidthButton.Shape) throws -> (
        across: Int, down: Int
    ) {
        let button = WidthButton(width: width, shape: shape, isSelected: false, action: {})
        let picture = try #require(RenderedImage(button))
        let strongest = (0..<picture.height).flatMap { row in
            (0..<picture.width).map { picture.pixel(column: $0, row: row).alpha }
        }.max()
        let isInk = { (pixel: RenderedImage.Pixel) in Int(pixel.alpha) * 2 > Int(strongest ?? 0) }
        let across = picture.runs(inRow: picture.height / 2, where: isInk)
        let down = picture.runs(inColumn: picture.width / 2, where: isInk)
        return (across.map(\.count).max() ?? 0, down.map(\.count).max() ?? 0)
    }

    @Test("the brush is three dots that grow, as round as they are large")
    func dots() throws {
        let thin = try ink(.thin, .dot)
        let medium = try ink(.medium, .dot)
        let thick = try ink(.thick, .dot)
        #expect(thin.across < medium.across && medium.across < thick.across)
        #expect(thin.down < medium.down && medium.down < thick.down)
        for dot in [thin, medium, thick] {
            #expect(abs(dot.across - dot.down) <= 2, "\(dot) is not round")
        }
        // 5, 9 and 14 points, to within a pixel of the edge that is half in.
        #expect((4...6).contains(thin.across), "\(thin)")
        #expect((8...10).contains(medium.across), "\(medium)")
        #expect((13...15).contains(thick.across), "\(thick)")
    }

    @Test("a width is three lines that thicken, long in all of them")
    func lines() throws {
        let thin = try ink(.thin, .line)
        let medium = try ink(.medium, .line)
        let thick = try ink(.thick, .line)
        #expect(thin.down < medium.down && medium.down < thick.down)
        // 16 points long, and 1.5, 3 and 6 points thick, to within a pixel.
        for line in [thin, medium, thick] {
            #expect((15...17).contains(line.across), "\(line) is not a line of 16 points")
        }
        #expect((1...3).contains(thin.down), "\(thin)")
        #expect((2...4).contains(medium.down), "\(medium)")
        #expect((5...7).contains(thick.down), "\(thick)")
    }

    @Test("a width that is not on is gray, and the one that is on is in the accent color")
    func widthsAreGrayUntilOn() throws {
        for scheme in [ColorScheme.light, .dark] {
            for shape in [WidthButton.Shape.line, .dot] {
                let resting = try #require(
                    RenderedImage(
                        WidthButton(width: .thick, shape: shape, isSelected: false, action: {}),
                        colorScheme: scheme))
                let middle = resting.pixel(column: resting.width / 2, row: resting.height / 2)
                // The color of the text would be all there is of the ink, 255 of 255; gray is
                // what is left of it at about half, and the ink is there to be seen.
                #expect((60..<200).contains(Int(middle.alpha)), "\(shape) in \(scheme): \(middle)")
            }
        }
        let on = try #require(
            RenderedImage(WidthButton(width: .thick, shape: .dot, isSelected: true, action: {})))
        #expect(on.pixel(column: on.width / 2, row: on.height / 2).isAccent())
    }

    // MARK: Drawn

    /// The card as it draws itself.
    private func picture(of state: EditorState) throws -> RenderedImage {
        let host = NSHostingView(
            rootView: AttributeLayerCard(state: state)
                .environment(\.locale, Locale(identifier: "en")))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    private func differs(_ first: EditorState, _ second: EditorState) throws -> Int {
        let one = try picture(of: first)
        let two = try picture(of: second)
        let whole = CGRect(x: 0, y: 0, width: one.width, height: one.height)
        return one.differences(from: two, in: whole)
    }

    @Test("the card shows which of the two pictures is on: it looks different with each")
    func choiceIsShown() throws {
        for tool in [EditorTool.rectangle, .ellipse, .text] {
            let hollow = state(tool: tool)
            let solid = state(tool: tool)
            if tool == .text { solid.setTextBackground(.solid) } else { solid.setFilled(true) }
            #expect(try differs(hollow, solid) > 40, "\(tool)")
        }
        let pixels = state(tool: .mosaic)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        #expect(try differs(pixels, blur) > 40, "the effect")
    }

    @Test("the brush of a mosaic shows its width: three dots, and the one that is on is another")
    func brushIsShown() throws {
        var pictures: [RenderedImage] = []
        for width in AnnotationWidth.allCases {
            let mosaic = state(tool: .mosaic)
            mosaic.setWidth(width)
            pictures.append(try picture(of: mosaic))
        }
        let whole = CGRect(x: 0, y: 0, width: pictures[0].width, height: pictures[0].height)
        for index in pictures.indices.dropFirst() {
            #expect(
                pictures[0].differences(from: pictures[index], in: whole) > 20,
                "\(AnnotationWidth.allCases[index]) looks like the thin one")
        }
    }

    /// What a pixel is as a gray: the same in the three colors, to within a few levels.
    private func isNeutral(_ pixel: RenderedImage.Pixel) -> Bool {
        let levels = [Int(pixel.red), Int(pixel.green), Int(pixel.blue)]
        return (levels.max() ?? 0) - (levels.min() ?? 0) <= 6
    }

    @Test("a choice of pictures has nothing behind it, and the one that is not on is gray")
    func choiceIsPlainAndQuiet() throws {
        // The second picture of the choice: it is the last group of a rectangle, an ellipse and a
        // text, and the first of a mosaic, where it is the blur. The one that is not on has no
        // tint, so what is behind it shows.
        for tool in [EditorTool.rectangle, .ellipse, .text, .mosaic] {
            let card = state(tool: tool)
            let width = ideal(AttributeLayerCard(state: card)).width
            let left = tool == .mosaic ? 12 + 28 + 2 : width - 12 - 28
            let image = try picture(of: card)
            let scale = CGFloat(image.width) / width
            func pixel(_ x: CGFloat) -> RenderedImage.Pixel {
                image.pixel(column: Int(x * scale), row: Int(20 * scale))
            }

            // The card at its right end, 6 points in, is as plain as it gets. A few points inside
            // the left edge of the button is a margin of it, where the picture is not, and a box
            // behind the pair would show.
            let plain = pixel(width - 6)
            let margin = pixel(left + 3)
            let differences = [
                Int(margin.red) - Int(plain.red), Int(margin.green) - Int(plain.green),
                Int(margin.blue) - Int(plain.blue),
            ]
            #expect(differences.allSatisfy { abs($0) <= 1 }, "\(tool): a box is behind it")

            // Inside the picture, 12 points in from the edge of the button, which is solid in
            // each of them and is not the stem of the T: in the color of the text it would be
            // near black, and it is gray.
            let inside = pixel(left + 12)
            #expect(isNeutral(inside), "\(tool): \(inside)")
            #expect((90...200).contains(Int(inside.red)), "\(tool) is not gray: \(inside)")
        }
    }
}
