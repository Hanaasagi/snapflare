import Testing

@testable import SnapFlare

struct BankCardRuleTests {
    private func found(_ text: String) -> [String] {
        BankCardRule.matches(in: text).texts(in: text)
    }

    @Test(
        "A card number is found in one piece, from 13 to 19 digits",
        arguments: [
            "4111111111119",  // 13 digits
            "41111111111114",  // 14
            "539012345678903",  // 15
            "6222021234567894",  // 16
            "4367421234567896",
            "3562123456789019",
            "6304567890123456781",  // 19
            "8112345678901239",  // a card that starts with 8
            "9212345678901236",  // and with 9
        ])
    func continuousNumbers(_ number: String) {
        #expect(found("卡号 \(number) 有效") == [number])
    }

    @Test(
        "A card number written in groups of four is found, with a space or a hyphen",
        arguments: [
            "6222 0212 3456 7894", "6222-0212-3456-7894", "6304 5678 9012 3456 781",
            "5390 1234 5678 903", "4111 1111 1111 9",
        ])
    func groupedNumbers(_ number: String) {
        #expect(found("卡号：\(number)，请核对") == [number])
    }

    @Test(
        "A number that fails the Luhn check is not a card number",
        arguments: ["6222021234567895", "4111111111118", "6304567890123456782"])
    func failsLuhn(_ number: String) {
        #expect(found(number).isEmpty)
    }

    @Test(
        "A number that starts with a digit no card starts with is left alone, though it passes",
        arguments: [
            "1234567890123452",  // starts with 1
            "200000000000008",  // 2
            "71234567890123455",  // 7
            "01234567890123452",  // 0
        ])
    func leadingDigit(_ number: String) {
        #expect(Luhn.isValid(number.compactMap(\.wholeNumberValue)))
        #expect(found(number).isEmpty)
    }

    @Test("One digit repeated is not a card number, though it passes the Luhn check")
    func oneDigitRepeated() {
        let digits = "6666666666666"
        #expect(Luhn.isValid(digits.compactMap(\.wholeNumberValue)))
        #expect(found(digits).isEmpty)
    }

    @Test(
        "A number with fewer than 13 digits or more than 19 is left alone",
        arguments: ["622202123456", "62220212345678941234"])
    func otherLengths(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test(
        "Groups of four with fewer than 13 digits or more than 19 are left alone, though they pass",
        arguments: ["6222 0212 3452", "6222 0212 3456 7890 1234"])
    func groupedOtherLengths(_ text: String) {
        #expect(Luhn.isValid(text.compactMap(\.wholeNumberValue)))
        #expect(found(text).isEmpty)
    }

    @Test("A number is not taken out of the middle of longer digits")
    func notFromTheMiddle() {
        #expect(!found("96222021234567894").contains("6222021234567894"))
        #expect(!found("62220212345678940").contains("6222021234567894"))
    }

    @Test("A card number is not taken from either end of 20 digits")
    func notFromTheEndsOfTwentyDigits() {
        #expect(Luhn.isValid("6304567890123456781".compactMap(\.wholeNumberValue)))
        #expect(found("96304567890123456781").isEmpty)  // a card with a digit before it
        #expect(found("63045678901234567819").isEmpty)  // and with one after it
    }

    @Test("Groups are not taken out of the middle of longer digits either")
    func groupsNotFromTheMiddle() {
        #expect(found("96222 0212 3456 7894").isEmpty)
        #expect(found("6222 0212 3456 7894123").isEmpty)
    }

    @Test("The match is of the category bank card")
    func category() {
        #expect(BankCardRule.matches(in: "6222021234567894").map(\.category) == [.bankCard])
    }

    @Test("Matches come in the order they are in the text, in groups or not")
    func order() {
        #expect(
            found("6222 0212 3456 7894 / 4111111111119")
                == ["6222 0212 3456 7894", "4111111111119"])
    }
}

struct LuhnTests {
    @Test("The number that is used to show the check passes, and changes of it do not")
    func passes() {
        #expect(Luhn.isValid([7, 9, 9, 2, 7, 3, 9, 8, 7, 1, 3]))
        #expect(!Luhn.isValid([7, 9, 9, 2, 7, 3, 9, 8, 7, 1, 4]))
        #expect(!Luhn.isValid([7, 9, 9, 2, 7, 3, 9, 8, 7, 3, 3]))
    }

    @Test("Nothing passes without digits")
    func empty() {
        #expect(!Luhn.isValid([]))
    }

    @Test("A single 0 passes and a single 5 does not")
    func singleDigits() {
        #expect(Luhn.isValid([0]))
        #expect(!Luhn.isValid([5]))
    }
}
