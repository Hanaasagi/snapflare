import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The bar of the editor window and the card of its attributes, measured without a window: the
/// size a hosting view asks for is the narrowest it can be. How they look is for the Previews
/// (L3), and the clicks on them for the L4 steps of F-005.
@MainActor
@Suite("EditorBars")
struct EditorBarsTests {
    /// The narrowest an editor window is.
    private static let smallestWidth = EditorGeometry.minimumContentSize.width
    /// The widest a card may be: the layer keeps the margin of the window on each side of it.
    private static let widestCard = smallestWidth - 2 * AttributeLayerGeometry.windowMargin
    private static let languages = ["en", "zh-Hans"]

    private func state(tool: EditorTool = .arrow) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        return state
    }

    /// The main bar of a state, with the automatic mosaic of the editor, or one that finds nothing.
    private func mainBar(_ state: EditorState, auto: AutoMosaic? = nil) -> EditorMainBar {
        EditorMainBar(
            state: state, auto: auto ?? AutoMosaic(state: state, detect: { [] }), onSave: {},
            onCopy: {})
    }

    /// An editor and its automatic mosaic, in one of the states of the button.
    private struct ButtonCase {
        let name: String
        let state: EditorState
        let auto: AutoMosaic
    }

    /// The button of the automatic mosaic in each of its states: nothing, a detection that does
    /// not end, five regions, and a hundred and fifty. A test lets the detection go with
    /// `release`.
    private func buttonCases() -> [ButtonCase] {
        func make(_ name: String, regions: Int = 0, detecting: Bool = false) -> ButtonCase {
            let editor = state()
            let rects = (0..<regions).map {
                CGRect(x: 10, y: 3 * CGFloat($0), width: 50, height: 2)
            }
            _ = editor.addAutoRegions(rects)
            let auto = AutoMosaic(
                state: editor,
                detect: {
                    try await Task.sleep(for: .seconds(3600))
                    return []
                })
            if detecting { auto.buttonTapped() }
            return ButtonCase(name: name, state: editor, auto: auto)
        }
        return [
            make("idle"), make("detecting", detecting: true), make("5 regions", regions: 5),
            make("150 regions", regions: 150),
        ]
    }

    private func release(_ cases: [ButtonCase]) {
        for each in cases { each.auto.cancel() }
    }

    /// What the view asks for, in the given language, when nothing limits it.
    private func ideal<Content: View>(_ view: Content, language: String) -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    @Test(
        "The main bar is as high as the bar the system gives and fits the narrowest window, with each of the twelve tools on"
    )
    func mainBarSize() {
        // This process measures about 16 points more than the application does, so what fits
        // here fits there with room to spare.
        for language in Self.languages {
            for tool in EditorTool.allCases {
                let size = ideal(mainBar(state(tool: tool)), language: language)
                #expect(size.height == EditorChrome.standard.barHeight, "\(language) \(tool)")
                #expect(size.width <= Self.smallestWidth, "\(language) \(tool): \(size.width)")
            }
        }
    }

    @Test("The main bar is as wide in every state of the button of the automatic mosaic")
    func mainBarDoesNotDependOnTheButton() {
        let cases = buttonCases()
        defer { release(cases) }
        for language in Self.languages {
            let widths = cases.map {
                ideal(mainBar($0.state, auto: $0.auto), language: language).width
            }
            #expect(Set(widths).count == 1, "\(language): \(widths)")
        }
    }

    @Test("Save and Copy are dimmed while it detects, and the tools at the other end are not")
    func exportButtonsDimWhileDetecting() throws {
        let cases = buttonCases()
        defer { release(cases) }
        func picture(_ each: ButtonCase, disabledAllOver: Bool = false) throws -> RenderedImage {
            let bar = mainBar(each.state, auto: each.auto)
            let view = bar.environment(\.locale, Locale(identifier: "en"))
            return try #require(RenderedImage(view.disabled(disabledAllOver)))
        }
        let idle = try picture(cases[0])
        let detecting = try picture(cases[1])
        #expect(idle.width == detecting.width && idle.height == detecting.height)

        // The right end of the bar is Save and then Copy (the button of the automatic mosaic is
        // just before them, and shows what it is doing); the left end, after the room that is
        // left for the traffic lights, the zoom and the first of the tools. The two are dimmed
        // one by one: a bar that dims only one of them changes in one place.
        let right = CGRect(x: idle.width - 130, y: 0, width: 130, height: idle.height)
        let left = CGRect(
            x: Int(EditorChrome.standard.leadingInset), y: 0, width: 300, height: idle.height)
        let dimmed = idle.changedRuns(from: detecting, in: right)
        #expect(dimmed.count == 2, "Save and Copy are not both dimmed: \(dimmed)")
        #expect(idle.differences(from: detecting, in: left) == 0, "the tools are not as they were")

        // A bar that is disabled all over shows how this renderer draws a dimmed Save and Copy:
        // the ones of the bar that detects are drawn so, and the ones of the bar at rest are not.
        // (Different is not enough: a bar that dims them at rest and not while it detects would
        // be different too.)
        let disabled = try picture(cases[0], disabledAllOver: true)
        for run in dimmed {
            let frame = CGRect(x: run.lowerBound, y: 0, width: run.count, height: idle.height)
            #expect(
                detecting.differences(from: disabled, in: frame) == 0, "\(run): not dimmed")
            #expect(idle.differences(from: disabled, in: frame) > 10, "\(run): dimmed at rest")
        }
    }

    @Test("The room left for the traffic lights is empty: nothing of the bar is drawn in it")
    func roomForTheLights() throws {
        let picture = try #require(RenderedImage(mainBar(state())))
        let inset = Int(EditorChrome.standard.leadingInset)
        // Not the last row: the line under the bar goes all the way across.
        for row in 0..<(picture.height - 1) {
            let drawn = picture.runs(inRow: row) { !$0.isEmpty }.filter { $0.lowerBound < inset }
            #expect(drawn.isEmpty, "row \(row): \(drawn)")
        }
    }

    @Test("The bar has a line under it all the way across: that is where the canvas begins")
    func lineUnderTheBar() throws {
        let picture = try #require(RenderedImage(mainBar(state())))
        let last = picture.runs(inRow: picture.height - 1) { !$0.isEmpty }
        #expect(last == [0..<picture.width], "\(last)")
    }

    @Test("The main bar is as wide for 1600% as for 5%: the percentage never moves a button")
    func mainBarDoesNotDependOnTheZoomText() {
        for language in Self.languages {
            let small = state()
            small.userZoomed(to: 0.05)
            let large = state()
            large.userZoomed(to: 16)
            let fit = state()
            #expect(
                ideal(mainBar(small), language: language).width
                    == ideal(mainBar(large), language: language).width, "\(language)")
            #expect(
                ideal(mainBar(fit), language: language).width
                    == ideal(mainBar(large), language: language).width, "\(language)")
        }
    }

    @Test(
        "The card of the attributes is 47 points high in every state, and fits the narrowest window"
    )
    func cardSize() {
        let arrow = state()
        let filledRectangle = state(tool: .rectangle)
        filledRectangle.setFilled(true)
        let pen = state(tool: .pen)
        let pixels = state(tool: .mosaic)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        blur.setStrength(.strong)
        let text = state(tool: .text)
        let largeBackedText = state(tool: .text)
        largeBackedText.setTextSize(.pt96)
        largeBackedText.setTextBackground(.solid)
        let typed = state(tool: .text)
        typed.pointerDown(at: CGPoint(x: 50, y: 50))
        typed.textChanged(to: "Hello")
        let line = state(tool: .line)
        let weakSpotlight = state(tool: .spotlight)
        weakSpotlight.setDim(.weak)
        let strongSpotlight = state(tool: .spotlight)
        strongSpotlight.setDim(.strong)
        let states = [
            ("arrow", arrow), ("rectangle", filledRectangle), ("pen", pen),
            ("mosaic of pixels", pixels), ("mosaic of blur", blur), ("text", text),
            ("text, large, on a background", largeBackedText), ("text being typed", typed),
            ("line", line), ("spotlight, weak", weakSpotlight),
            ("spotlight, strong", strongSpotlight),
        ]
        for language in Self.languages {
            for (name, state) in states {
                let size = ideal(AttributeLayerCard(state: state), language: language)
                #expect(size.height == AttributeLayerGeometry.layerHeight, "\(language) \(name)")
                #expect(size.width <= Self.widestCard, "\(language) \(name): \(size.width)")
            }
        }
    }

    @Test("The card has twelve points on each side of its row")
    func cardSides() {
        for language in Self.languages {
            let row = ideal(EditorAttributeBar(state: state()), language: language).width
            let card = ideal(AttributeLayerCard(state: state()), language: language).width
            #expect(card == row + 24, "\(language): \(card) and \(row)")
        }
    }

    @Test(
        "The card of the pen is the line's, the arrow's has the style too, the mosaic has its own")
    func strokeCards() {
        for language in Self.languages {
            let arrow = ideal(AttributeLayerCard(state: state()), language: language)
            let pen = ideal(AttributeLayerCard(state: state(tool: .pen)), language: language)
            let line = ideal(AttributeLayerCard(state: state(tool: .line)), language: language)
            #expect(pen == line, "\(language)")
            // The arrow has one group more: its two styles (M11.12).
            #expect(arrow.width > pen.width, "\(language)")

            let mosaic = ideal(AttributeLayerCard(state: state(tool: .mosaic)), language: language)
            #expect(mosaic.width != arrow.width, "\(language)")
        }
    }

    @Test("The card of the line is a color and a width, without the styles of the arrow")
    func lineCard() {
        for language in Self.languages {
            let arrow = ideal(AttributeLayerCard(state: state()), language: language)
            let line = ideal(AttributeLayerCard(state: state(tool: .line)), language: language)
            let pen = ideal(AttributeLayerCard(state: state(tool: .pen)), language: language)
            #expect(line == pen, "\(language)")
            #expect(line.width < arrow.width, "\(language)")
        }
    }

    @Test("The card of the spotlight has the dim and no color, width or fill")
    func spotlightCard() {
        for language in Self.languages {
            let arrow = ideal(AttributeLayerCard(state: state()), language: language)
            let weak = state(tool: .spotlight)
            weak.setDim(.weak)
            let strong = state(tool: .spotlight)
            strong.setDim(.strong)
            let weakSize = ideal(AttributeLayerCard(state: weak), language: language)
            let strongSize = ideal(AttributeLayerCard(state: strong), language: language)
            // One block of 132 points, where the arrow's card has eight colors and three widths.
            #expect(weakSize.width < 200, "\(language): \(weakSize) \(arrow)")
            #expect(weakSize.width < arrow.width, "\(language): \(weakSize) \(arrow)")
            // And nothing moves under a drag of the dim.
            #expect(weakSize == strongSize, "\(language)")
        }
    }

    @Test("The dim that is set is the one that shows: the card looks different with each dim")
    func dimIsShown() throws {
        // The width of the card says only that there is a control, not which value it has, and a
        // card that always showed the middle one would be as wide as this one.
        for language in Self.languages {
            var pictures: [RenderedImage] = []
            for dim in SpotlightDim.presets {
                let dimmed = state(tool: .spotlight)
                dimmed.setDim(dim)
                pictures.append(try picture(of: dimmed, language: language))
            }
            let again = state(tool: .spotlight)
            again.setDim(.weak)
            let weakAgain = try picture(of: again, language: language)

            let whole = CGRect(x: 0, y: 0, width: pictures[0].width, height: pictures[0].height)
            #expect(
                pictures[0].differences(from: weakAgain, in: whole) == 0,
                "\(language): the same dim is drawn the same")
            for (index, picture) in pictures.enumerated().dropFirst() {
                // The filled part of the block is as wide as the number says, so two dims have
                // it of different widths, and the number is another.
                #expect(
                    pictures[0].differences(from: picture, in: whole) > 20,
                    "\(language): \(SpotlightDim.presets[index]) looks like weak")
            }
        }
    }

    @Test("The card of a region of the automatic mosaic has no brush, a mosaic's has")
    func regionCardHasNoWidth() {
        let region = state()
        region.addAutoRegions([CGRect(x: 100, y: 100, width: 200, height: 100)])
        region.selectTool(.select)
        region.pointerDown(at: CGPoint(x: 200, y: 150))
        region.pointerUp(at: CGPoint(x: 200, y: 150), constrained: false)
        #expect(region.selectedAnnotation?.kind == .region)
        for language in Self.languages {
            let regionCard = ideal(AttributeLayerCard(state: region), language: language)
            let mosaic = ideal(
                AttributeLayerCard(state: state(tool: .mosaic)), language: language)
            #expect(regionCard.width < mosaic.width, "\(language): \(regionCard) \(mosaic)")
        }
    }

    /// A hosting view as it draws itself, in a bitmap with no window: what `cacheDisplay` draws is
    /// what the hosting view shows, with the controls of AppKit that SwiftUI uses among it.
    private func drawn(_ host: NSView) throws -> RenderedImage {
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    /// The card as it draws itself.
    private func picture(of state: EditorState, language: String) throws -> RenderedImage {
        let host = NSHostingView(
            rootView: AttributeLayerCard(state: state)
                .environment(\.locale, Locale(identifier: language)))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        return try drawn(host)
    }

    @Test("The button follows the automatic mosaic while the bar is shown")
    func buttonFollowsTheController() throws {
        let editor = state()
        let auto = AutoMosaic(
            state: editor,
            detect: {
                try await Task.sleep(for: .seconds(3600))
                return []
            })
        defer { auto.cancel() }
        let host = NSHostingView(
            rootView: mainBar(editor, auto: auto)
                .environment(\.locale, Locale(identifier: "en")))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(x: 0, y: 0, width: 900, height: EditorChrome.standard.barHeight)
        let idle = try drawn(host)

        auto.buttonTapped()
        let detecting = try drawn(host)
        let whole = CGRect(x: 0, y: 0, width: idle.width, height: idle.height)
        #expect(detecting.differences(from: idle, in: whole) > 20, "detecting")

        auto.cancel()
        let again = try drawn(host)
        #expect(again.differences(from: idle, in: whole) == 0, "idle again")
    }

    @Test("The size menu shows the size that is set: the card looks different with each size")
    func sizeIsShown() throws {
        // A menu whose label the system flattens shows no number at all, and the bar then looks
        // the same with any size, which is what the first version of this menu did on screen.
        for language in Self.languages {
            var pictures: [RenderedImage] = []
            for size in TextSize.allCases {
                let sized = state(tool: .text)
                sized.setTextSize(size)
                pictures.append(try picture(of: sized, language: language))
            }
            let again = state(tool: .text)
            again.setTextSize(.pt12)
            let twelveAgain = try picture(of: again, language: language)

            let whole = CGRect(x: 0, y: 0, width: pictures[0].width, height: pictures[0].height)
            #expect(
                pictures[0].differences(from: twelveAgain, in: whole) == 0,
                "\(language): the same size is drawn the same")
            for (index, picture) in pictures.enumerated().dropFirst() {
                // Two digits that are not the same make a good many pixels of difference.
                #expect(
                    pictures[0].differences(from: picture, in: whole) > 20,
                    "\(language): \(TextSize.allCases[index]) looks like 12pt")
            }
        }
    }

    @Test(
        "The card of a mosaic is as wide with any effect and strength: nothing moves under a click")
    func mosaicCardDoesNotDependOnTheChoice() {
        let pixels = state(tool: .mosaic)
        pixels.setEffect(.pixelate)
        pixels.setStrength(.weak)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        blur.setStrength(.strong)
        for language in Self.languages {
            #expect(
                ideal(AttributeLayerCard(state: pixels), language: language)
                    == ideal(AttributeLayerCard(state: blur), language: language), "\(language)")
        }
    }

    @Test("The card of a text is as wide with any size, color and background: nothing moves")
    func textCardDoesNotDependOnTheChoice() {
        let largeBacked = state(tool: .text)
        largeBacked.setTextSize(.pt96)
        largeBacked.setTextBackground(.solid)
        largeBacked.setColor(.white)
        for language in Self.languages {
            let first = ideal(AttributeLayerCard(state: state(tool: .text)), language: language)
            // Each of the eight sizes: the number in the menu is two digits in all of them.
            for size in TextSize.allCases {
                let sized = state(tool: .text)
                sized.setTextSize(size)
                let sizedCard = ideal(AttributeLayerCard(state: sized), language: language)
                #expect(sizedCard == first, "\(language) \(size): \(sizedCard) vs \(first)")
            }
            let backedSize = ideal(AttributeLayerCard(state: largeBacked), language: language)
            let bubble = state(tool: .text)
            bubble.setTextBackground(.callout)
            #expect(ideal(AttributeLayerCard(state: bubble), language: language) == first)
            #expect(first == backedSize, "\(language) look: \(first) vs \(backedSize)")
        }
    }

    @Test(
        "The card of a shape has the fill switch, and the one of a text the background switch, that an arrow's, a pen's, does not"
    )
    func fillSwitchIsForShapes() {
        let arrow = ideal(AttributeLayerCard(state: state()), language: "en").width
        let rectangle = ideal(AttributeLayerCard(state: state(tool: .rectangle)), language: "en")
            .width
        let ellipse = ideal(AttributeLayerCard(state: state(tool: .ellipse)), language: "en").width
        let pen = ideal(AttributeLayerCard(state: state(tool: .pen)), language: "en").width
        let text = ideal(AttributeLayerCard(state: state(tool: .text)), language: "en").width
        // Both the fill of a shape and the style of an arrow are one group of two pictures, so
        // those two cards are as wide as each other, and wider than a pen's (M11.12).
        #expect(rectangle == arrow)
        #expect(ellipse == rectangle)
        #expect(pen < arrow)
        // Text has a third background icon. Its size menu replaces the line width group.
        let textState = state(tool: .text)
        let bar = EditorAttributeBar(state: textState)
        let menu = ideal(
            bar.controls(of: .textSize, kind: .text, style: AnnotationStyle()), language: "en"
        ).width
        let widths = ideal(
            bar.controls(of: .width, kind: .arrow, style: AnnotationStyle()), language: "en"
        ).width
        #expect(text == arrow - widths + menu + 30)
        #expect(text > pen)
    }
}
