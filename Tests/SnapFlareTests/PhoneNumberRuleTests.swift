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

    // MARK: Other countries

    @Test(
        "A number of another country is found with its plus sign and country code",
        arguments: [
            "+1 (415) 555-0138", "+1 （415） 555-0138", "+1-415-555-0138", "+1 415 555 0138",
            "+44 20 7946 0958", "+49 30 901820", "+81 3-1234-5678", "+33 1 23 45 67 89",
            "+65 6123 4567", "＋1 415 555 0138", "+4930901820", "+61 4 1234 5678",
        ])
    func internationalForms(_ number: String) {
        #expect(found("Phone: \(number), thanks") == [number])
    }

    @Test("A number of North America is found without the country code, when it has its groups")
    func northAmericanForms() {
        for number in [
            "(415) 555-0138", "（415） 555-0138", "415-555-0138", "415.555.0138", "415 555 0138",
        ] {
            #expect(found("Call \(number) today") == [number], "\(number)")
        }
    }

    @Test("A number with a plus sign for the mainland is still one match, and the same as before")
    func plusAndMainland() {
        #expect(PhoneNumberRule.matches(in: "+86 138 1234 5678").count == 1)
        #expect(found("+86-138-1234-5678") == ["+86-138-1234-5678"])
        #expect(found("+86 10 12345678") == ["+86 10 12345678"])
    }

    @Test(
        "What has a plus sign or groups of digits, and is not a phone number, is left alone",
        arguments: [
            "UTC+08:00", "Pacific Time (UTC−08:00)", "Pacific Time （UTC-08:00）", "+2.5%",
            "+1 more", "v1.2.3+20130313144700", "1+2345678", "+123", "+12 34", "+8613",
            "+1 23 45 67", "+1234567890123456", "123-456-7890", "415-555-01", "2026-12-01",
            "2026-12-01 14:35:08", "192.168.100.2345", "255.255.255.255", "v520.530.1234",
            "(400) 820-8820", "（800）810 8888", "415-155-0138", "415-055-0138",
        ])
    func notInternationalNumbers(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test(
        "Digits that run on with one hyphen in them are a code and not a number of North America",
        arguments: [
            // The goods number of an order page.
            "SKU-202612-1042", "商品编号 SKU-202612-1042", "202612-1042", "Item 415555-0138",
            "A-415555-0138", "编号：415555-0138。",
        ])
    func codesAreNotNorthAmerican(_ text: String) {
        #expect(found(text).isEmpty, "\(text)")
    }

    @Test("The brackets round the area stand for the mark after it: a number needs none then")
    func bracketsNeedNoMarkAfterThem() {
        for number in ["(415)555-0138", "（415）555-0138"] {
            #expect(found("Call \(number) today") == [number], "\(number)")
        }
    }

    @Test("A zero after the plus sign is no country code: only the number after it is found")
    func zeroIsNoCountryCode() {
        #expect(found("+0 415 555 0138") == ["415 555 0138"])
    }

    @Test("Digits inside a longer token are not a landline: the token is something else")
    func landlineInsideAToken() {
        for text in [
            "ghp" + "_0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ", "x0123456789y", "id_01012345678",
            "token0123456789", "0123456789abcdef",
        ] {
            #expect(found(text).isEmpty, "\(text)")
        }
    }

    @Test("A landline is still found next to Chinese characters")
    func landlineNextToChinese() {
        #expect(found("电话0755-1234567") == ["0755-1234567"])
        #expect(found("0755-1234567传真") == ["0755-1234567"])
    }
}
