import Foundation

/// The words that say what the value beside them is (F-103, ADR-029): the labels of a phone
/// number, of a name, of a password, in each language that the app knows.
///
/// The words are data. Each language has a file of its own (`Resources/hints-<language>.json`), so
/// a language is added with its file and its name in `languages`, and no rule changes. A file
/// says, for each kind of value, which labels are exactly one of its words (`whole`) and which
/// labels end with one of them (`endings`): the words of a label of a number or of a secret may
/// have more before them ("Home Phone", "Wi-Fi Password"), those of a name and of an address are
/// exactly these and no more.
///
/// The words only say what a value is, as one piece of evidence among others (`Evidence`): a key
/// that is none of them is still the key of a value, which may be a name or a credential by what
/// it is. A word that is missing costs the evidence of that word and nothing else, and so does a
/// file that is missing or cannot be read: the lexicon of the languages that could be read is what
/// there is.
///
/// A label and the words are compared by their letters and digits alone, without case, accents
/// and width: the recognizer reads "María" as "Maria", and a page may have its text in full-width
/// letters.
struct HintLexicon: Sendable {
    /// The languages that have a file, in the order that they are read.
    static let languages = ["zh-Hans", "en"]

    /// The lexicon of the app: every language, read from the resources of the app once.
    static let live = HintLexicon(bundle: .snapflare)

    /// The order in which the kinds are asked: the first that has the label wins, so the label of
    /// the password of a phone is the label of a secret.
    private static let order: [SensitiveLabels.Kind] = [
        .secret, .idNumber, .bankCard, .phoneNumber, .address, .name, .partOfName,
    ]

    private static let kinds: [String: SensitiveLabels.Kind] = [
        "secret": .secret, "idNumber": .idNumber, "bankCard": .bankCard,
        "phoneNumber": .phoneNumber, "address": .address, "name": .name,
        "partOfName": .partOfName,
    ]

    /// What a file says: the language, and for each kind the words, as they are written.
    private struct File: Decodable {
        struct Group: Decodable {
            let kind: String
            let whole: [String]?
            let endings: [String]?
        }
        let language: String
        let labels: [Group]
    }

    /// The words of one kind in one language, as they are written and as they are compared.
    private struct Words {
        let language: String
        let kind: SensitiveLabels.Kind
        let whole: [String]
        let endings: [String]
    }

    /// For each kind in the order of asking: the words of all the languages, as they are compared.
    private struct Lookup {
        let kind: SensitiveLabels.Kind
        let whole: Set<String>
        let endings: [String]

        func matches(_ key: String) -> Bool {
            whole.contains(key) || endings.contains { key.hasSuffix($0) }
        }
    }

    private let words: [Words]
    private let lookups: [Lookup]

    /// A lexicon of the files that `languages` name in `bundle`. A file that is not there, or that
    /// is not what it should be, is left out.
    init(bundle: Bundle, languages: [String] = HintLexicon.languages) {
        self.init(
            files: languages.compactMap { language in
                bundle.url(forResource: "hints-\(language)", withExtension: "json")
                    .flatMap { try? Data(contentsOf: $0) }
            })
    }

    /// A lexicon of files that are given as they are: the ones that cannot be read are left out.
    init(files: [Data]) {
        let decoded = files.compactMap { try? JSONDecoder().decode(File.self, from: $0) }
        let words = decoded.flatMap { file in
            file.labels.compactMap { group -> Words? in
                guard let kind = Self.kinds[group.kind] else { return nil }
                return Words(
                    language: file.language, kind: kind, whole: group.whole ?? [],
                    endings: group.endings ?? [])
            }
        }
        self.words = words
        lookups = Self.order.map { kind in
            let ofKind = words.filter { $0.kind == kind }
            return Lookup(
                kind: kind,
                whole: Set(ofKind.flatMap(\.whole).map(Self.fold).filter { !$0.isEmpty }),
                endings: ofKind.flatMap(\.endings).map(Self.fold).filter { !$0.isEmpty })
        }
    }

    /// What `text` is the label of, or nil when no word says so. A text with nothing in it after
    /// folding is none, as the words that have nothing in them are left out.
    func kind(of text: String) -> SensitiveLabels.Kind? {
        let key = Self.fold(text)
        return lookups.first { $0.matches(key) }?.kind
    }

    /// The labels of `kind` that are exactly one of the words, as they are written, in the files
    /// of `languages`: what a rule that looks for a label in a line is built from.
    func wholeLabels(of kind: SensitiveLabels.Kind, in languages: [String]) -> [String] {
        words.filter { $0.kind == kind && languages.contains($0.language) }.flatMap(\.whole)
    }

    /// The languages that were read.
    var loadedLanguages: [String] {
        var seen: [String] = []
        for words in words where !seen.contains(words.language) { seen.append(words.language) }
        return seen
    }

    /// The letters and digits of `text` without case, accents and width: what a label is judged
    /// by. What is only ASCII, which most of the labels are, is not looked at any further.
    static func fold(_ text: String) -> String {
        let folded =
            text.allSatisfy(\.isASCII)
            ? text.lowercased()
            : text.folding(
                options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
        return String(folded.filter { $0.isLetter || $0.isNumber })
    }
}
