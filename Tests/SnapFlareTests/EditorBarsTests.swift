import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The two bars of the editor window, measured without a window: the size a hosting view asks
/// for is the narrowest the bar can be. How they look is for the Previews (L3), and the clicks on
/// them for the L4 steps of F-005.
@MainActor
@Suite("EditorBars")
struct EditorBarsTests {
    /// The narrowest an editor window is.
    private static let smallestWidth = EditorGeometry.minimumContentSize.width
    private static let languages = ["en", "zh-Hans"]

    private func state(tool: EditorTool = .arrow) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        return state
    }

    /// The main bar of a state, with the button of the automatic mosaic as `words` says: with
    /// the words, with the picture only, or, when it is nil, as the room it has decides.
    private func mainBar(
        _ state: EditorState, auto: AutoMosaic? = nil, words: Bool? = nil
    ) -> EditorMainBar {
        EditorMainBar(
            state: state, auto: auto ?? AutoMosaic(state: state, detect: { [] }),
            autoMosaicWords: words, onSave: {}, onCopy: {})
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

    /// How much wider than the narrowest window the main bar may be, as this process measures it:
    /// the known problem `toolbar-width`. With the picture only on the button of the automatic
    /// mosaic the bar needs 608 points in English and 598 in Chinese in the application, and the
    /// narrowest window is 600: the Chinese bar fits, and in English "Save" and "Copy" are cut
    /// short. This process measures 16 points more than the application does (624 and 614). The
    /// product owner decided on 2026-12-01 to leave it until the toolbar is worked on again. The
    /// bar must not get wider than it is; whoever makes it narrower takes this allowance out.
    private static let knownOverflow: CGFloat = 28

    @Test(
        "The main bar is 44 points high, and no wider than the narrowest window and the known overflow, with each tool on"
    )
    func mainBarSize() {
        for language in Self.languages {
            for tool in EditorTool.allCases {
                let size = ideal(mainBar(state(tool: tool), words: false), language: language)
                #expect(size.height == EditorGeometry.mainBarHeight, "\(language) \(tool)")
                #expect(
                    size.width <= Self.smallestWidth + Self.knownOverflow,
                    "\(language) \(tool): \(size.width)")
            }
        }
    }

    @Test("The main bar is as wide in every state of the button of the automatic mosaic")
    func mainBarDoesNotDependOnTheButton() {
        let cases = buttonCases()
        defer { release(cases) }
        for language in Self.languages {
            for words in [true, false] {
                let widths = cases.map {
                    ideal(mainBar($0.state, auto: $0.auto, words: words), language: language).width
                }
                #expect(Set(widths).count == 1, "\(language) words \(words): \(widths)")
            }
        }
    }

    /// The main bar as it draws itself at `width`, in a bitmap with no window.
    private func picture(_ bar: EditorMainBar, width: CGFloat, language: String) throws
        -> RenderedImage
    {
        try #require(
            RenderedImage(
                bar.frame(width: width, height: EditorGeometry.mainBarHeight)
                    .environment(\.locale, Locale(identifier: language))))
    }

    @Test("The button has its words when the window has room for them, and not when it has not")
    func wordsWhenThereIsRoom() throws {
        for language in Self.languages {
            let editor = state()
            // How wide the bar with the words is, laid out by the engine that draws the pictures
            // below, and not by the hosting view that `ideal` asks: that one came out two or three
            // points narrower in some processes (the first run after a build was one), and a
            // picture that wide has no room for the words.
            let wordsWidth = CGFloat(
                try #require(
                    RenderedImage(
                        mainBar(editor, words: true)
                            .environment(\.locale, Locale(identifier: language)))
                ).width)
            let whole = CGRect(
                x: 0, y: 0, width: wordsWidth, height: EditorGeometry.mainBarHeight)
            let narrowWhole = CGRect(
                x: 0, y: 0, width: Self.smallestWidth, height: EditorGeometry.mainBarHeight)

            // As wide as the bar with the words is: it has them.
            let wide = try picture(mainBar(editor), width: wordsWidth, language: language)
            let withWords = try picture(
                mainBar(editor, words: true), width: wordsWidth, language: language)
            let withoutWords = try picture(
                mainBar(editor, words: false), width: wordsWidth, language: language)
            #expect(wide.differences(from: withWords, in: whole) == 0, "\(language) wide")
            #expect(wide.differences(from: withoutWords, in: whole) > 50, "\(language) wide")

            // At the narrowest window: the picture only.
            let narrow = try picture(mainBar(editor), width: Self.smallestWidth, language: language)
            let narrowWithout = try picture(
                mainBar(editor, words: false), width: Self.smallestWidth, language: language)
            #expect(
                narrow.differences(from: narrowWithout, in: narrowWhole) == 0, "\(language) narrow")

            // A little narrower than the bar with the words: the words go.
            let almost = try picture(mainBar(editor), width: wordsWidth - 1, language: language)
            let almostWithout = try picture(
                mainBar(editor, words: false), width: wordsWidth - 1, language: language)
            #expect(almost.differences(from: almostWithout, in: whole) == 0, "\(language) almost")
        }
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

    @Test("The attribute bar is 36 points high in every state, and fits the narrowest window")
    func attributeBarSize() {
        let arrow = state()
        let filledRectangle = state(tool: .rectangle)
        filledRectangle.setFilled(true)
        let hint = state(tool: .select)
        let pen = state(tool: .pen)
        let pixels = state(tool: .mosaic)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        blur.setStrength(.strong)
        let text = state(tool: .text)
        let largeBackedText = state(tool: .text)
        largeBackedText.setTextSize(.pt96)
        largeBackedText.setFilled(true)
        let typed = state(tool: .text)
        typed.pointerDown(at: CGPoint(x: 50, y: 50))
        typed.textChanged(to: "Hello")
        let states = [
            ("arrow", arrow), ("rectangle", filledRectangle), ("hint", hint), ("pen", pen),
            ("mosaic of pixels", pixels), ("mosaic of blur", blur), ("text", text),
            ("text, large, on a background", largeBackedText), ("text being typed", typed),
        ]
        for language in Self.languages {
            for (name, state) in states {
                let size = ideal(EditorAttributeBar(state: state), language: language)
                #expect(size.height == EditorGeometry.attributeBarHeight, "\(language) \(name)")
                #expect(size.width <= Self.smallestWidth, "\(language) \(name): \(size.width)")
            }
        }
    }

    @Test("The attribute bar of the pen is the one of the arrow, and the mosaic has its own")
    func strokeBars() {
        for language in Self.languages {
            let arrow = ideal(EditorAttributeBar(state: state()), language: language)
            let pen = ideal(EditorAttributeBar(state: state(tool: .pen)), language: language)
            #expect(pen == arrow, "\(language)")

            let mosaic = ideal(EditorAttributeBar(state: state(tool: .mosaic)), language: language)
            #expect(mosaic.width != arrow.width, "\(language)")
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

    /// The attribute bar as it draws itself.
    private func picture(of state: EditorState, language: String) throws -> RenderedImage {
        let host = NSHostingView(
            rootView: EditorAttributeBar(state: state)
                .environment(\.locale, Locale(identifier: language)))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(
            x: 0, y: 0, width: Self.smallestWidth, height: EditorGeometry.attributeBarHeight)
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
            rootView: mainBar(editor, auto: auto, words: true)
                .environment(\.locale, Locale(identifier: "en")))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(x: 0, y: 0, width: 900, height: EditorGeometry.mainBarHeight)
        let idle = try drawn(host)

        auto.buttonTapped()
        let detecting = try drawn(host)
        let whole = CGRect(x: 0, y: 0, width: idle.width, height: idle.height)
        #expect(detecting.differences(from: idle, in: whole) > 50, "detecting")

        auto.cancel()
        let again = try drawn(host)
        #expect(again.differences(from: idle, in: whole) == 0, "idle again")
    }

    @Test("The size menu shows the size that is set: the bar looks different with each size")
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
        "The bar of a mosaic is as wide with any effect and strength: nothing moves under a click")
    func mosaicBarDoesNotDependOnTheChoice() {
        let pixels = state(tool: .mosaic)
        pixels.setEffect(.pixelate)
        pixels.setStrength(.weak)
        let blur = state(tool: .mosaic)
        blur.setEffect(.blur)
        blur.setStrength(.strong)
        for language in Self.languages {
            #expect(
                ideal(EditorAttributeBar(state: pixels), language: language)
                    == ideal(EditorAttributeBar(state: blur), language: language), "\(language)")
        }
    }

    @Test("The bar of a text is as wide with any size, color and background: nothing moves")
    func textBarDoesNotDependOnTheChoice() {
        let largeBacked = state(tool: .text)
        largeBacked.setTextSize(.pt96)
        largeBacked.setFilled(true)
        largeBacked.setColor(.white)
        for language in Self.languages {
            let first = ideal(EditorAttributeBar(state: state(tool: .text)), language: language)
            // Each of the eight sizes: the number in the menu is two digits in all of them.
            for size in TextSize.allCases {
                let sized = state(tool: .text)
                sized.setTextSize(size)
                let sizedBar = ideal(EditorAttributeBar(state: sized), language: language)
                #expect(sizedBar == first, "\(language) \(size): \(sizedBar) vs \(first)")
            }
            let backedSize = ideal(EditorAttributeBar(state: largeBacked), language: language)
            #expect(first == backedSize, "\(language) look: \(first) vs \(backedSize)")
        }
    }

    @Test(
        "The attribute bar of a shape has the fill switch, and the one of a text the background switch, that an arrow's, a pen's, does not"
    )
    func fillSwitchIsForShapes() {
        let arrow = ideal(EditorAttributeBar(state: state()), language: "en").width
        let rectangle = ideal(EditorAttributeBar(state: state(tool: .rectangle)), language: "en")
            .width
        let ellipse = ideal(EditorAttributeBar(state: state(tool: .ellipse)), language: "en").width
        let pen = ideal(EditorAttributeBar(state: state(tool: .pen)), language: "en").width
        let text = ideal(EditorAttributeBar(state: state(tool: .text)), language: "en").width
        #expect(rectangle > arrow)
        #expect(ellipse == rectangle)
        #expect(pen == arrow)
        #expect(text > arrow)
    }
}
