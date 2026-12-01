import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The button of the automatic mosaic on the main bar (F-103), measured and drawn in no window:
/// how big it is in each of its states, that it looks pressed when there are regions, and that it
/// is dimmed while it detects. What it says is tested with the texts (`AutoMosaicStrings`), how
/// it looks is for its Previews, and the click on it for the L4 steps of F-103.
@MainActor
@Suite("AutoMosaicButton")
struct AutoMosaicButtonTests {
    private static let languages = ["en", "zh-Hans"]
    private static let states: [AutoMosaic.ButtonState] = [
        .idle, .detecting, .hasRegions(5), .hasRegions(150),
    ]

    private func button(_ state: AutoMosaic.ButtonState) -> AutoMosaicButton {
        AutoMosaicButton(state: state, action: {})
    }

    /// What the view asks for, in the given language, when nothing limits it.
    private func ideal(_ view: some View, language: String) -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    @Test("the button is as big as the other buttons of the bar, in every state and language")
    func sizedLikeTheOthers() {
        for language in Self.languages {
            let undo = ideal(
                BarButton(symbol: "arrow.uturn.backward", title: "editor.action.undo", action: {}),
                language: language)
            for state in Self.states {
                #expect(ideal(button(state), language: language) == undo, "\(language) \(state)")
            }
        }
    }

    @Test("it looks pressed when there are regions, and in no other state")
    func pressedWithRegions() throws {
        // Left of the picture, inside the rounded corner of the button.
        func corner(_ state: AutoMosaic.ButtonState) throws -> RenderedImage.Pixel {
            let image = try #require(RenderedImage(button(state)))
            return image.pixel(column: 2, row: image.height / 2)
        }

        #expect(try corner(.idle).isEmpty, "idle")
        #expect(try corner(.detecting).isEmpty, "detecting")
        #expect(!(try corner(.hasRegions(5)).isEmpty), "regions")
    }

    @Test("the picture follows the state, and no number is on it: that is in the tooltip")
    func followTheState() throws {
        let idle = try #require(RenderedImage(button(.idle)))
        let five = try #require(RenderedImage(button(.hasRegions(5))))
        let many = try #require(RenderedImage(button(.hasRegions(150))))
        let frame = CGRect(x: 0, y: 0, width: idle.width, height: idle.height)

        #expect(idle.differences(from: five, in: frame) > 0, "idle and regions look alike")
        #expect(five.differences(from: many, in: frame) == 0, "the number is on the button")
    }

    @Test("while it detects, the button draws the picture of the idle one, only dimmer")
    func dimmedWhileDetecting() throws {
        // The capsule on the picture says that it detects, so the button says nothing of it:
        // no spinner, no words. It is dimmed, as a button is that cannot be used.
        let idle = try #require(RenderedImage(button(.idle)))
        let detecting = try #require(RenderedImage(button(.detecting)))
        #expect(idle.width == detecting.width && idle.height == detecting.height)

        func strengths(_ image: RenderedImage) -> [Int] {
            (0..<image.height).flatMap { row in
                (0..<image.width).map { Int(image.pixel(column: $0, row: row).alpha) }
            }
        }
        let pairs = Array(zip(strengths(idle), strengths(detecting)))

        // A symbol is drawn in the label color, which is itself not quite solid: the strongest
        // pixels of the idle button are about 85 percent. "Solid" here means a quarter or more.
        #expect(pairs.filter { $0.0 >= 64 }.count > 20, "the picture of the idle button")
        #expect(pairs.filter { $0.0 == 0 && $0.1 > 0 }.isEmpty, "something that is not there idle")
        #expect(pairs.filter { $0.0 >= 64 && $0.1 < 10 }.isEmpty, "the picture is not all there")
        #expect(pairs.filter { $0.1 > $0.0 }.isEmpty, "brighter than idle")
        #expect(pairs.map(\.1).max() ?? 255 < 128, "not dimmed")
    }
}
