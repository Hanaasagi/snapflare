import Foundation
import NaturalLanguage

/// The names of people as the system's language tagger knows them (F-103, ADR-029): the only place
/// that uses `NaturalLanguage`, as `VisionTextRecognizer` is the only one that uses `Vision`.
///
/// The tagger works on the device and sends nothing anywhere. The text it is given is only in
/// memory, and nothing of it is logged.
///
/// A text is a name when at least four in five of its letters are in the names that the tagger
/// found in it. The language that the tagger is told is the one of the script: Han characters are
/// Simplified Chinese, anything else English, which is the model that the tagger has for the Latin
/// script.
///
/// The models of names are assets of the system that a machine may or may not have. Each script is
/// tried once on a name that is made up, and a script whose model does not know it is taken to have
/// no names at all: the recognition is then what it is without names, not broken.
struct NaturalLanguageNames: NameRecognizing {
    static let live = NaturalLanguageNames()

    /// The longest text that is asked: a name is short, and a long text is not one.
    private static let longest = 40

    /// The share of the letters of a text that has to be in names for the text to be one.
    private static let share = 0.8

    /// Whether the models of the machine know the names of a script. It is a parameter so that a
    /// test can tell what a machine does without a model on a machine that has it.
    private let hasModel: @Sendable (Script) -> Bool

    init(hasModel: @escaping @Sendable (Script) -> Bool = NaturalLanguageNames.isAvailable) {
        self.hasModel = hasModel
    }

    func isPersonalName(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.mayBeAName(value) else { return false }
        let script = Self.script(of: value)
        guard hasModel(script) else { return false }
        return Self.isName(value, script: script)
    }

    /// What a name can be before the tagger is asked: 2 to 40 characters, a letter among them,
    /// and no digit.
    static func mayBeAName(_ value: String) -> Bool {
        (2...longest).contains(value.count) && !value.contains(where: \.isNumber)
            && value.contains(where: \.isLetter)
    }

    enum Script { case han, latin }

    /// Han when more than half of the characters are ideographs.
    static func script(of text: String) -> Script {
        let han = text.filter { $0.unicodeScalars.contains { $0.properties.isIdeographic } }.count
        return Double(han) / Double(max(1, text.count)) > 0.5 ? .han : .latin
    }

    /// Whether the models of this machine know a name of the script, found out once.
    static func isAvailable(_ script: Script) -> Bool {
        switch script {
        case .han: hanWorks
        case .latin: latinWorks
        }
    }

    private static let latinWorks = isName("Emily Parker", script: .latin)
    private static let hanWorks = isName("林晓宁", script: .han)

    /// The language that the tagger is told a text of a script is in.
    static func languageCode(of script: Script) -> String {
        switch script {
        case .han: "zh-Hans"
        case .latin: "en"
        }
    }

    /// Whether the tagger takes the letters of `value` for the letters of names.
    ///
    /// A new tagger is made for each text: it is not made for use from more than one thread.
    static func isName(_ value: String, script: Script) -> Bool {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = value
        let all = value.startIndex..<value.endIndex
        tagger.setLanguage(NLLanguage(rawValue: languageCode(of: script)), range: all)
        var tagged = 0
        tagger.enumerateTags(
            in: all, unit: .word, scheme: .nameType,
            options: [.omitWhitespace, .omitPunctuation, .joinNames]
        ) { tag, range in
            if tag == .personalName { tagged += value[range].filter(\.isLetter).count }
            return true
        }
        return areEnough(tagged: tagged, of: value.filter(\.isLetter).count)
    }

    /// Whether `tagged` of `letters` letters being in names is enough for a text to be a name.
    static func areEnough(tagged: Int, of letters: Int) -> Bool {
        letters > 0 && Double(tagged) / Double(letters) >= share
    }
}
