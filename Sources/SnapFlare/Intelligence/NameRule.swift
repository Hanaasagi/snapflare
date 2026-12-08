import Foundation

/// The names of people (F-103), found by the label in front of them in the same line:
/// "联系人：林晓宁", "Contact: Emily Parker". A name has no form that a rule could know; the label
/// is all there is to go by, so only the labels that surely stand for a person are used
/// (`SensitiveLabels`), and what follows has to look like a name.
///
/// A label and a colon is what is looked for anywhere in a line. A label and a name with only
/// blanks between them is a name only when they are all of the line: the recognizer read them
/// together; in the middle of a sentence "联系人 请及时回复" is not one. When the label is in a
/// line of its own, `LabeledValues` looks at the line beside it.
enum NameRule {
    static func matches(in text: String) -> [SensitiveMatch] {
        let found = patterns.flatMap { $0.ranges(in: text, group: 1) }
            .filter { SensitiveLabels.accepts(String(text[$0]), as: .name) }
        return found.united().map { SensitiveMatch(category: .name, range: $0) }
    }

    private static let chineseName = #"([\p{Han}·•]{2,6})"#
    private static let latinName = #"(\p{Lu}[\p{L}'’.\-]*(?: \p{Lu}[\p{L}'’.\-]*){1,3})"#

    /// The labels of a name that a line is searched for: the ones in the data of the Chinese of
    /// the simplified characters and of English, as they have always been. The other languages
    /// are found where a key and a value are two lines, or one line with a colon in it
    /// (`LabeledValues`).
    private static let chineseLabels = alternatives(
        HintLexicon.live.wholeLabels(of: .name, in: ["zh-Hans"]))
    private static let latinLabels = alternatives(
        HintLexicon.live.wholeLabels(of: .name, in: ["en"]))

    /// The name is the group 1. The case of a label of letters is of no matter, the case of a name
    /// is: a name begins with a capital letter. A language whose data could not be read has no
    /// patterns: a pattern of labels that are nothing would find a name after any colon.
    private static let patterns: [Pattern] = {
        let chinese = !chineseLabels.isEmpty
        let latin = !latinLabels.isEmpty
        var patterns: [Pattern] = []
        if chinese {
            patterns.append(Pattern("(?:" + chineseLabels + #")[ \t]*[:：][ \t]*"# + chineseName))
        }
        if latin {
            patterns.append(
                Pattern(#"(?<!\p{L})(?i:"# + latinLabels + #")[ \t]*[:：][ \t]*"# + latinName))
        }
        if chinese {
            patterns.append(
                Pattern(#"^[ \t]*(?:"# + chineseLabels + #")[ \t]+"# + chineseName + #"[ \t]*$"#))
        }
        if latin {
            patterns.append(
                Pattern(#"^[ \t]*(?i:"# + latinLabels + #")[ \t]+"# + latinName + #"[ \t]*$"#))
        }
        return patterns
    }()

    /// The labels as the alternatives of a pattern: the longest first, and a blank between the
    /// words of a label may be missing, as the recognizer sometimes leaves it out.
    private static func alternatives(_ labels: [String]) -> String {
        labels.sorted { $0.count > $1.count }
            .map { label in
                label.split(separator: " ")
                    .map { NSRegularExpression.escapedPattern(for: String($0)) }
                    .joined(separator: " ?")
            }
            .joined(separator: "|")
    }
}
