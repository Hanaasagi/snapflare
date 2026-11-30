import Testing

@testable import SnapFlare

struct PhoneNumberRuleTests {
    private func found(_ text: String) -> [String] {
        PhoneNumberRule.matches(in: text).texts(in: text)
    }

    @Test(
        "A mobile number is found written in one piece, in groups and with the country code",
        arguments: [
            "13812345678", "138 1234 5678", "138-1234-5678", "138 12345678", "+86 13812345678",
            "+86-138-1234-5678", "8613812345678", "＋86 13812345678",
        ])
    func mobileForms(_ number: String) {
        #expect(found("手机 \(number)，请联系") == [number])
    }

    @Test(
        "A landline is found with its area code, in brackets or not",
        arguments: [
            "010-12345678", "021 12345678", "(0755)12345678", "0755-1234567", "02112345678",
        ])
    func landlineForms(_ number: String) {
        #expect(found("电话：\(number)。") == [number])
    }

    @Test("Every number of a text is found, in the order they are in it")
    func severalNumbers() {
        #expect(
            found("A：13812345678 / B：13987654321 / 座机 010-87654321")
                == ["13812345678", "13987654321", "010-87654321"])
    }

    @Test("A landline in front of a mobile number is found first, in the order of the text")
    func landlineBeforeMobile() {
        #expect(found("座机 010-87654321 / 手机 13812345678") == ["010-87654321", "13812345678"])
    }

    @Test(
        "Digits that are not a phone number are left alone",
        arguments: [
            "12345678901",  // 11 digits, but no mobile number starts with 12
            "1381234567",  // 10 digits
            "138123456789",  // 12 digits: a longer number than a phone number
            "913812345678",  // a digit in front
            "2024013112345678",  // a phone number in the middle of a longer number
            "订单号 123456789012",
            "2024-01-31 18:30",
            "0755",  // an area code without a number
            "400-820-8820",  // service hotlines are not personal numbers
            "800 810 8888",
            "4008208820",  // a hotline in one piece: a landline starts with 0
            "8008108888",
            "1732941234567",  // a timestamp in milliseconds
            "123456789",  // a QQ number
            "v1.13.8.2024",
        ])
    func notPhoneNumbers(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("What is in front of the number and after it is not part of the match")
    func onlyTheNumber() {
        let text = "手机号：13812345678，微信同号"
        let matches = PhoneNumberRule.matches(in: text)
        #expect(matches.map(\.category) == [.phoneNumber])
        #expect(matches.texts(in: text) == ["13812345678"])
    }
}
