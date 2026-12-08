import CoreGraphics
import Testing

@testable import SnapFlare

/// The recognizer of names that a detector is given reaches the pairing of keys and values, and
/// the detector that the app uses has the one of the system.
struct SensitiveDetectorNamesTests {
    /// A key and a value that is a name, one line each, as a recognizer would read a card.
    private func card(_ names: any NameRecognizing) -> SensitiveDetector {
        SensitiveDetector(
            plan: DetectionPlan(passes: [.whole], wholeLimit: 10_000),
            recognize: { _ in
                [
                    FixedLine(
                        text: "Pilot", box: CGRect(x: 0.1, y: 0.2, width: 0.15, height: 0.1)),
                    FixedLine(
                        text: "Emily Parker",
                        box: CGRect(x: 0.4, y: 0.2, width: 0.3, height: 0.1)),
                ]
            }, names: names)
    }

    private var picture: CGImage {
        TestImages.flat(width: 400, height: 200, red: 1, green: 1, blue: 1)
    }

    @Test("Without names a name beside a key that is no label is not covered")
    func withoutNames() async throws {
        #expect(try await card(NoNames()).detect(in: picture, scale: 1).isEmpty)
    }

    @Test("With names it is, as a name")
    func withNames() async throws {
        let found = try await card(StubNames("Emily Parker")).detect(in: picture, scale: 1)
        #expect(found.map(\.categories) == [[.name]])
    }

    @Test("The detector of the app asks the tagger of the system")
    func liveNames() {
        #expect(SensitiveDetector.live.names is NaturalLanguageNames)
    }
}
