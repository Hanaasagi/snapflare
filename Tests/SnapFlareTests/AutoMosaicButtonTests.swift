import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The button of the automatic mosaic on the main bar (F-103), measured and drawn in no window:
/// how big it is in each of its states, with the words and without, and that it looks pressed
/// when there are regions. What it says is tested with the texts (`AutoMosaicStrings`), how it
/// looks is for its Previews, and the click on it for the L4 steps of F-103.
@MainActor
@Suite("AutoMosaicButton")
struct AutoMosaicButtonTests {
    private static let languages = ["en", "zh-Hans"]
    private static let states: [AutoMosaic.ButtonState] = [
        .idle, .detecting, .hasRegions(5), .hasRegions(150),
    ]

    private func button(_ state: AutoMosaic.ButtonState, words: Bool) -> AutoMosaicButton {
        AutoMosaicButton(state: state, showsWords: words, action: {})
    }

    /// What the view asks for, in the given language, when nothing limits it.
    private func ideal(_ view: some View, language: String) -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    @Test("with the picture only, the button is as big as the other buttons of the bar")
    func pictureOnly() {
        for language in Self.languages {
            let undo = ideal(
                BarButton(symbol: "arrow.uturn.backward", title: "editor.action.undo", action: {}),
                language: language)
            for state in Self.states {
                #expect(
                    ideal(button(state, words: false), language: language) == undo,
                    "\(language) \(state)")
            }
        }
    }

    @Test("with the words, the button is as wide in every state, so that the bar does not move")
    func wordsDoNotMoveTheBar() {
        for language in Self.languages {
            let pictureOnly = ideal(button(.idle, words: false), language: language)
            let sizes = Self.states.map { ideal(button($0, words: true), language: language) }
            #expect(Set(sizes.map(\.width)).count == 1, "\(language): \(sizes)")
            #expect(Set(sizes.map(\.height)) == [pictureOnly.height], "\(language): \(sizes)")
            #expect(sizes[0].width > pictureOnly.width + 40, "\(language): \(sizes)")
        }
    }

    @Test("it looks pressed when there are regions, and in no other state")
    func pressedWithRegions() throws {
        for words in [false, true] {
            // Left of the picture and of the words, inside the rounded corner of the button.
            func corner(_ state: AutoMosaic.ButtonState) throws -> RenderedImage.Pixel {
                let image = try #require(RenderedImage(button(state, words: words)))
                return image.pixel(column: 2, row: image.height / 2)
            }

            #expect(try corner(.idle).isEmpty, "idle, words \(words)")
            #expect(try corner(.detecting).isEmpty, "detecting, words \(words)")
            #expect(!(try corner(.hasRegions(5)).isEmpty), "regions, words \(words)")
        }
    }

    @Test("the picture and the words follow the state: no two states look alike")
    func followTheState() throws {
        // Without the words the button has no number, so five regions and 150 look alike.
        let withoutNumbers: [AutoMosaic.ButtonState] = [.idle, .detecting, .hasRegions(5)]
        for (words, states) in [(false, withoutNumbers), (true, Self.states)] {
            let images = try states.map { try #require(RenderedImage(button($0, words: words))) }
            let frame = CGRect(x: 0, y: 0, width: images[0].width, height: images[0].height)
            for first in images.indices {
                for second in images.indices where second > first {
                    #expect(
                        images[first].differences(from: images[second], in: frame) > 0,
                        "words \(words): \(states[first]) and \(states[second]) look alike")
                }
            }
        }
    }
}
