import Testing

@testable import SnapFlare

/// A recognizer of names that knows the ones it is given: what the tests that need a name use
/// instead of what a machine has installed.
struct StubNames: NameRecognizing {
    let names: Set<String>

    init(_ names: String...) { self.names = Set(names) }

    func isPersonalName(_ text: String) -> Bool {
        names.contains(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// What tells a name (ADR-029). The tests of the system's tagger are of what no model is needed
/// for, and of one name for each script, which a machine that has the model for it has to know.
struct NameRecognizingTests {
    @Test("Without a recognizer nothing is a name")
    func noNames() {
        #expect(!NoNames().isPersonalName("Emily Parker"))
        #expect(!NoNames().isPersonalName("林晓宁"))
    }

    @Test("The stub knows the names it is given, whatever blanks are round them")
    func stub() {
        let names = StubNames("Emily Parker")
        #expect(names.isPersonalName("Emily Parker"))
        #expect(names.isPersonalName("  Emily Parker\n"))
        #expect(!names.isPersonalName("Emily"))
    }

    @Test(
        "A text that cannot be a name is refused without the tagger",
        arguments: [
            "", "   ", "E", "12345", "Emily 13800001234", "---", "，。",
            String(repeating: "Emily ", count: 8),
        ])
    func notNames(_ text: String) {
        #expect(!NaturalLanguageNames.live.isPersonalName(text), "\(text)")
    }

    @Test("The script of a text is Han when most of its characters are ideographs")
    func scripts() {
        #expect(NaturalLanguageNames.script(of: "林晓宁") == .han)
        #expect(NaturalLanguageNames.script(of: "欧阳娜娜") == .han)
        #expect(NaturalLanguageNames.script(of: "Emily Parker") == .latin)
        #expect(NaturalLanguageNames.script(of: "María García") == .latin)
        #expect(NaturalLanguageNames.script(of: "Li 晓宁 Wang") == .latin)
        // Three of five characters are ideographs, and two of four are not more than half.
        #expect(NaturalLanguageNames.script(of: "林晓宁Li") == .han)
        #expect(NaturalLanguageNames.script(of: "林晓Li") == .latin)
    }

    @Test("A text that may be a name is 2 to 40 characters, has a letter and has no digit")
    func mayBeAName() {
        #expect(NaturalLanguageNames.mayBeAName("林晓"))
        #expect(NaturalLanguageNames.mayBeAName(String(repeating: "a", count: 40)))
        #expect(!NaturalLanguageNames.mayBeAName("林"))
        #expect(!NaturalLanguageNames.mayBeAName(""))
        #expect(!NaturalLanguageNames.mayBeAName(String(repeating: "a", count: 41)))
        #expect(!NaturalLanguageNames.mayBeAName("Emily Parker 2"))
        #expect(!NaturalLanguageNames.mayBeAName("--"))
    }

    @Test("A text is a name when at least four in five of its letters are in names")
    func enoughOfTheLetters() {
        #expect(NaturalLanguageNames.areEnough(tagged: 4, of: 5))
        #expect(NaturalLanguageNames.areEnough(tagged: 5, of: 5))
        #expect(!NaturalLanguageNames.areEnough(tagged: 79, of: 100))
        #expect(!NaturalLanguageNames.areEnough(tagged: 0, of: 5))
        #expect(!NaturalLanguageNames.areEnough(tagged: 0, of: 0))
    }

    @Test("The tagger is told that Han characters are Simplified Chinese, and the rest English")
    func languages() {
        #expect(NaturalLanguageNames.languageCode(of: .han) == "zh-Hans")
        #expect(NaturalLanguageNames.languageCode(of: .latin) == "en")
    }

    @Test(
        "A name of the Latin script is found, on a machine that has the model for it",
        .enabled(if: NaturalLanguageNames.isAvailable(.latin)))
    func latinName() {
        #expect(NaturalLanguageNames.live.isPersonalName("Emily Parker"))
        #expect(NaturalLanguageNames.live.isPersonalName("  Emily Parker \n"))
        #expect(!NaturalLanguageNames.live.isPersonalName("please call me back tomorrow"))
    }

    @Test(
        "A name of Han characters is found, on a machine that has the model for it",
        .enabled(if: NaturalLanguageNames.isAvailable(.han)))
    func hanName() {
        #expect(NaturalLanguageNames.live.isPersonalName("林晓宁"))
    }

    @Test(
        "A script that is said to have no model has no names, though the machine has one",
        .enabled(if: NaturalLanguageNames.isAvailable(.latin)))
    func noModelNoNames() {
        #expect(NaturalLanguageNames(hasModel: { _ in true }).isPersonalName("Emily Parker"))
        #expect(!NaturalLanguageNames(hasModel: { _ in false }).isPersonalName("Emily Parker"))
    }

    @Test("A script that the model of the machine does not know has no names, and nothing fails")
    func scriptWithoutAModel() {
        for script in [NaturalLanguageNames.Script.han, .latin]
        where !NaturalLanguageNames.isAvailable(script) {
            let text = script == .han ? "林晓宁" : "Emily Parker"
            #expect(!NaturalLanguageNames.live.isPersonalName(text))
        }
    }
}
