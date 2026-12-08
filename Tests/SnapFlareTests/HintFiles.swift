import Foundation
import Testing

@testable import SnapFlare

/// What the files of words say, read without the lexicon: for the tests that check the files
/// themselves, and not what is made of them.
enum HintFiles {
    /// The kinds of value that a file may name, as it writes them.
    static let kinds: [String: SensitiveLabels.Kind] = [
        "secret": .secret, "idNumber": .idNumber, "bankCard": .bankCard,
        "phoneNumber": .phoneNumber, "address": .address, "name": .name,
        "partOfName": .partOfName,
    ]

    /// One group of a file: the kind as it is written, and the words of that kind.
    struct Group {
        let kind: String
        let whole: [String]
        let endings: [String]

        var words: [String] { whole + endings }
    }

    /// What the file of a language says: the language, and each group of words.
    static func read(_ language: String) throws -> (language: String, groups: [Group]) {
        let url = try #require(
            Bundle.snapflare.url(forResource: "hints-\(language)", withExtension: "json"),
            "hints-\(language).json is not in the bundle")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        let root = try #require(object as? [String: Any])
        let groups = try #require(root["labels"] as? [[String: Any]])
        return (
            try #require(root["language"] as? String),
            groups.map {
                Group(
                    kind: $0["kind"] as? String ?? "", whole: $0["whole"] as? [String] ?? [],
                    endings: $0["endings"] as? [String] ?? [])
            }
        )
    }
}
