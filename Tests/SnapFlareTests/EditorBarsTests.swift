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

    @Test("The main bar is 44 points high and fits the narrowest window, in both languages")
    func mainBarSize() {
        for language in Self.languages {
            let size = ideal(mainBar(state()), language: language)
            #expect(size.height == EditorGeometry.mainBarHeight, "\(language)")
            #expect(size.width <= Self.smallestWidth, "\(language): \(size.width)")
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
        for language in Self.languages {
            for (name, state) in [("arrow", arrow), ("rectangle", filledRectangle), ("hint", hint)]
            {
                let size = ideal(EditorAttributeBar(state: state), language: language)
                #expect(size.height == EditorGeometry.attributeBarHeight, "\(language) \(name)")
                #expect(size.width <= Self.smallestWidth, "\(language) \(name): \(size.width)")
            }
        }
    }

    @Test("The attribute bar of a shape has the fill switch that an arrow's does not")
    func fillSwitchIsForShapes() {
        let arrow = ideal(EditorAttributeBar(state: state()), language: "en").width
        let rectangle = ideal(EditorAttributeBar(state: state(tool: .rectangle)), language: "en")
            .width
        let ellipse = ideal(EditorAttributeBar(state: state(tool: .ellipse)), language: "en").width
        #expect(rectangle > arrow)
        #expect(ellipse == rectangle)
    }
}
