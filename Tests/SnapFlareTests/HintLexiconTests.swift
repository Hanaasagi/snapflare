import Foundation
import Testing

@testable import SnapFlare

/// The words that say what a value is, as data (ADR-029): that the words that were in the code are
/// read from their files and say what they said, and what a lexicon does with files that are
/// missing or broken. What `SensitiveLabels` makes of the words is in `SensitiveLabelsDataTests`.
struct HintLexiconTests {
    typealias Kind = SensitiveLabels.Kind

    /// The languages whose words were in the code before they were data.
    private static let moved = ["zh-Hans", "en"]

    // MARK: The files

    @Test("The files of the words that were in the code are in the app, and are read")
    func theMovedWordsAreRead() {
        for language in Self.moved {
            #expect(HintLexicon.languages.contains(language), "\(language)")
            #expect(HintLexicon.live.loadedLanguages.contains(language), "\(language)")
        }
    }

    @Test("A file says its language, and has groups of the kinds that there are, once each")
    func filesAreWhatTheySay() throws {
        for language in Self.moved {
            let data = try HintFiles.read(language)
            #expect(data.language == language, "\(language)")
            let kinds = data.groups.map(\.kind)
            #expect(Set(kinds).count == kinds.count, "\(language): a kind twice")
            #expect(kinds.allSatisfy { HintFiles.kinds[$0] != nil }, "\(language): \(kinds)")
            #expect(
                data.groups.allSatisfy { !$0.whole.isEmpty || !$0.endings.isEmpty },
                "\(language): an empty group")
        }
    }

    @Test("No word is empty once its case and marks are gone, and no word is there twice")
    func wordsAreWords() throws {
        for language in Self.moved {
            var seen: Set<String> = []
            for group in try HintFiles.read(language).groups {
                for word in group.words {
                    let folded = HintLexicon.fold(word)
                    #expect(!folded.isEmpty, "\(language): “\(word)”")
                    #expect(seen.insert(folded).inserted, "\(language): “\(word)” is there twice")
                }
            }
        }
    }

    @Test("Every word is the label of the kind that it is listed under")
    func everyWordIsOfItsKind() throws {
        for language in Self.moved {
            for group in try HintFiles.read(language).groups {
                let kind = try #require(HintFiles.kinds[group.kind])
                for word in group.words {
                    #expect(
                        HintLexicon.live.kind(of: word) == kind,
                        "\(language): “\(word)” is not \(group.kind)")
                }
            }
        }
    }

    // MARK: The words that were in the code

    /// The vocabulary of `SensitiveLabels` as it was before it was data, kind by kind.
    private static let oldWords: [(kind: Kind, whole: [String], endings: [String])] = [
        (
            .secret, [],
            [
                "password", "passcode", "passphrase", "secret", "secret key", "token", "api key",
                "apikey", "access key", "access key id", "private key", "signing key",
                "encryption key", "license key", "security code", "cvv", "cvc", "密码", "口令", "密钥",
                "秘钥", "私钥", "令牌", "安全码", "验证码",
            ]
        ),
        (
            .idNumber, [],
            [
                "身份证号", "身份证号码", "身份证", "证件号", "证件号码", "id number", "id no", "id card",
                "id card number", "passport number", "passport no",
            ]
        ),
        (
            .bankCard, [],
            [
                "银行卡号", "银联卡号", "信用卡号", "借记卡号", "储蓄卡号", "卡号", "银行卡", "信用卡", "借记卡",
                "储蓄卡", "银行账号", "card number", "card no", "credit card", "debit card",
                "bank card", "account number",
            ]
        ),
        (
            .phoneNumber, ["tel", "fax", "cell", "手机", "座机", "传真"],
            [
                "手机号", "手机号码", "电话", "电话号码", "联系电话", "联系方式", "phone", "phone number",
                "mobile", "mobile number", "telephone", "telephone number",
            ]
        ),
        (
            .address,
            [
                "address", "home address", "billing address", "shipping address", "mailing address",
                "delivery address", "street address", "work address", "office address",
                "company address", "registered address",
            ], ["地址", "住址", "所在地"]
        ),
        (
            .name,
            [
                "姓名", "联系人", "联系人姓名", "收件人", "收件人姓名", "收货人", "收货人姓名", "真实姓名",
                "客户姓名", "用户姓名", "持卡人", "持卡人姓名", "户名", "开户名", "账户名", "法人",
                "法定代表人", "申请人", "申请人姓名", "紧急联系人", "备用联系人", "患者姓名", "学生姓名",
                "家长姓名", "购买人", "订购人", "Contact", "Contact Name", "Contact Person",
                "Full Name", "Customer Name", "Recipient", "Recipient Name", "Cardholder",
                "Cardholder Name", "Card Holder", "Account Holder", "Account Holder Name",
                "Emergency Contact", "Patient Name", "Student Name", "Parent Name", "Real Name",
                "Legal Name", "Passenger Name", "Billing Name",
            ], []
        ),
        (
            .partOfName,
            [
                "姓", "名", "姓氏", "first name", "last name", "given name", "family name", "surname",
                "middle name",
            ], []
        ),
    ]

    @Test(
        "The words that were in the code say what they said, in the case that they are written in")
    func oldWordsSayWhatTheySaid() {
        for old in Self.oldWords {
            for word in old.whole + old.endings {
                #expect(HintLexicon.live.kind(of: word) == old.kind, "“\(word)”")
                #expect(HintLexicon.live.kind(of: word.uppercased()) == old.kind, "“\(word)”")
            }
        }
    }

    @Test("A label of a number or of a secret may have more before its word, one of a name may not")
    func moreBeforeTheWord() {
        for old in Self.oldWords where !old.endings.isEmpty {
            for word in old.endings {
                #expect(
                    HintLexicon.live.kind(of: "Wi-Fi \(word)") == old.kind, "“Wi-Fi \(word)”")
            }
        }
        #expect(HintLexicon.live.kind(of: "My Full Name") == nil)
        #expect(HintLexicon.live.kind(of: "Contact Us") == nil)
        #expect(HintLexicon.live.kind(of: "Email Address") == nil)
        #expect(HintLexicon.live.kind(of: "Name") == nil)
    }

    @Test("The first kind that has a label wins: the label of the password of a phone is a secret")
    func firstKindWins() {
        #expect(HintLexicon.live.kind(of: "Phone Password") == .secret)
        #expect(HintLexicon.live.kind(of: "ID Card Number") == .idNumber)
    }

    // MARK: Case, accents and width

    @Test("The case, the marks and the blanks of a label do not matter, and its digits do")
    func foldsCaseAndMarks() {
        #expect(HintLexicon.fold("Wi-Fi Password") == "wifipassword")
        #expect(HintLexicon.fold("  PHONE:  ") == "phone")
        #expect(HintLexicon.fold("Room 12-B") == "room12b")
        #expect(HintLexicon.fold("---") == "")
        #expect(HintLexicon.fold("") == "")
    }

    @Test("A label with an accent is the label that the recognizer reads without it")
    func foldsAccents() {
        #expect(HintLexicon.fold("Dirección de envío") == "direcciondeenvio")
        #expect(HintLexicon.fold("Direccion de envio") == "direcciondeenvio")
        #expect(HintLexicon.fold("Müller") == HintLexicon.fold("Muller"))
    }

    @Test("A label in full-width letters is the label in ordinary ones")
    func foldsWidth() {
        #expect(HintLexicon.fold("ＰＨＯＮＥ") == "phone")
        #expect(HintLexicon.live.kind(of: "ＰＨＯＮＥ") == .phoneNumber)
        #expect(HintLexicon.live.kind(of: "Ｐａｓｓｗｏｒｄ") == .secret)
    }

    // MARK: Words that are not there

    private func data(_ json: String) -> Data { Data(json.utf8) }

    private var english: Data {
        data(
            """
            { "language": "en", "labels": [
              { "kind": "phoneNumber", "whole": ["tel"], "endings": ["phone"] },
              { "kind": "name", "whole": ["Full Name"] } ] }
            """)
    }

    @Test("Without files there are no words, and nothing fails")
    func noFiles() {
        let none = HintLexicon(files: [])
        #expect(none.loadedLanguages.isEmpty)
        #expect(none.kind(of: "Phone") == nil)
        #expect(none.wholeLabels(of: .name, in: ["en"]).isEmpty)
    }

    @Test("A bundle that has no files has no words")
    func noBundleFiles() {
        let empty = HintLexicon(bundle: Bundle(for: BundleAnchor.self), languages: ["xx", "yy"])
        #expect(empty.loadedLanguages.isEmpty)
        #expect(empty.kind(of: "Phone") == nil)
    }

    @Test("A file that cannot be read is left out, and the others are what there is")
    func brokenFile() {
        let lexicon = HintLexicon(files: [data("{ not json"), english, data(#"{"labels": 3}"#)])
        #expect(lexicon.loadedLanguages == ["en"])
        #expect(lexicon.kind(of: "Home Phone") == .phoneNumber)
    }

    @Test("A group of a kind that is not known is left out, and a group with no words has none")
    func unknownKind() {
        let lexicon = HintLexicon(
            files: [
                data(
                    """
                    { "language": "en", "labels": [
                      { "kind": "colour", "whole": ["red"] },
                      { "kind": "address" },
                      { "kind": "name", "whole": ["Full Name"] } ] }
                    """)
            ])
        #expect(lexicon.kind(of: "red") == nil)
        #expect(lexicon.kind(of: "Full Name") == .name)
    }

    @Test("A word with no letter or digit in it matches nothing, and not everything")
    func emptyWords() {
        let lexicon = HintLexicon(
            files: [
                data(
                    """
                    { "language": "en", "labels": [
                      { "kind": "secret", "whole": ["", "--"], "endings": ["", ":", "  "] } ] }
                    """)
            ])
        #expect(lexicon.kind(of: "Anything") == nil)
        #expect(lexicon.kind(of: "") == nil)
        #expect(lexicon.kind(of: "::") == nil)
    }

    @Test("The labels that are exactly a word are given as written, for the languages asked")
    func wholeLabels() {
        let lexicon = HintLexicon(files: [english])
        #expect(lexicon.wholeLabels(of: .name, in: ["en"]) == ["Full Name"])
        #expect(lexicon.wholeLabels(of: .name, in: ["es"]).isEmpty)
        #expect(lexicon.wholeLabels(of: .phoneNumber, in: ["en"]) == ["tel"])
        let live = HintLexicon.live
        #expect(live.wholeLabels(of: .name, in: ["zh-Hans"]).contains("联系人"))
        #expect(!live.wholeLabels(of: .name, in: ["zh-Hans"]).contains("Full Name"))
        #expect(live.wholeLabels(of: .name, in: ["en"]).contains("Full Name"))
    }

    /// Something in the module for `Bundle(for:)`, which has no `hints-*.json` in it.
    private final class BundleAnchor {}
}
