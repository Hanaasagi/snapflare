import Foundation
import Testing

@testable import SnapFlare

/// `SensitiveLabels` has its words from the files of the languages (ADR-029): that every word of
/// every file that is read is still a label through it, with the limits that it has. The tests go
/// over the languages that are read, so that a language that is added is held to them as well.
struct SensitiveLabelsDataTests {
    @Test("No word is longer than the longest label, which it could never be the whole of or end")
    func wordsAreNotTooLong() throws {
        for language in HintLexicon.live.loadedLanguages {
            for group in try HintFiles.read(language).groups {
                for word in group.words {
                    #expect(word.count <= SensitiveLabels.longestLabel, "\(language): “\(word)”")
                }
            }
        }
    }

    @Test("Every word of every file is the label of the kind that it is listed under")
    func everyWordIsALabelOfItsKind() throws {
        for language in HintLexicon.live.loadedLanguages {
            for group in try HintFiles.read(language).groups {
                let kind = try #require(HintFiles.kinds[group.kind])
                for word in group.words {
                    #expect(
                        SensitiveLabels.kind(of: word) == kind,
                        "\(language): “\(word)” is not \(group.kind)")
                }
            }
        }
    }

    @Test("A label in full-width letters is the label in ordinary ones; blanks round it are none")
    func widthAndBlanksDoNotMatter() {
        #expect(SensitiveLabels.kind(of: "ＰＨＯＮＥ") == .phoneNumber)
        #expect(SensitiveLabels.kind(of: "Ｐａｓｓｗｏｒｄ") == .secret)
        #expect(SensitiveLabels.kind(of: "  Phone \n") == .phoneNumber)
        #expect(SensitiveLabels.kind(of: "  联系人 ") == .name)
    }

    @Test("A sentence that ends like a label is none: it is longer than any label")
    func aSentenceIsNoLabel() {
        let sentence = "Please enter your home phone number"
        #expect(sentence.count > SensitiveLabels.longestLabel)
        #expect(HintLexicon.live.kind(of: sentence) == .phoneNumber)
        #expect(SensitiveLabels.kind(of: sentence) == nil)
    }
}
