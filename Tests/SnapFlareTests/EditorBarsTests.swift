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

    private func mainBar(_ state: EditorState) -> EditorMainBar {
        EditorMainBar(state: state, onSave: {}, onCopy: {})
    }

    /// What the view asks for, in the given language, when nothing limits it.
    private func ideal<Content: View>(_ view: Content, language: String) -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    @Test("The main bar is 44 points high and fits the narrowest window, with each tool on")
    func mainBarSize() {
        for language in Self.languages {
            for tool in EditorTool.allCases {
                let size = ideal(mainBar(state(tool: tool)), language: language)
                #expect(size.height == EditorGeometry.mainBarHeight, "\(language) \(tool)")
                #expect(
                    size.width <= Self.smallestWidth, "\(language) \(tool): \(size.width)")
            }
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
        largeBackedText.setWidth(.thick)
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
        let small = state(tool: .text)
        small.setWidth(.thin)
        let large = state(tool: .text)
        large.setWidth(.thick)
        let largeBacked = state(tool: .text)
        largeBacked.setWidth(.thick)
        largeBacked.setFilled(true)
        largeBacked.setColor(.white)
        for language in Self.languages {
            let smallSize = ideal(EditorAttributeBar(state: small), language: language)
            let largeSize = ideal(EditorAttributeBar(state: large), language: language)
            let backedSize = ideal(EditorAttributeBar(state: largeBacked), language: language)
            #expect(smallSize == largeSize, "\(language) size: \(smallSize) vs \(largeSize)")
            #expect(largeSize == backedSize, "\(language) look: \(largeSize) vs \(backedSize)")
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
