import Foundation
import Testing

@testable import SnapFlare

struct SensitiveRulesTests {
    private func found(_ text: String) -> [(SensitiveCategory, String)] {
        SensitiveRules.matches(in: text).map { ($0.category, String(text[$0.range])) }
    }

    @Test("Every kind is found, each with its own category, in the order of the text")
    func allKinds() {
        let text =
            "姓名 张三 邮箱 zhang@example.com 手机 13812345678 "
            + "身份证 110105199003070017 卡 6222021234567894"
        let result = found(text)
        #expect(result.map(\.0) == [.email, .phoneNumber, .idNumber, .bankCard])
        #expect(
            result.map(\.1)
                == [
                    "zhang@example.com", "13812345678", "110105199003070017", "6222021234567894",
                ])
    }

    @Test("An address and a phone number are found in one line, address first")
    func addressAndPhone() {
        let text = "地址：上海市徐汇区漕溪北路 398 号 3 楼 电话 13812345678"
        let result = found(text)
        #expect(result.map(\.0) == [.address, .phoneNumber])
        #expect(result.first?.1 == "上海市徐汇区漕溪北路 398 号 3 楼")
        #expect(result.last?.1 == "13812345678")
    }

    @Test("Digits that pass both checks of an ID number and of a card are an ID number")
    func idNumberIsNotACard() {
        // 18 digits that are an ID number (the check character is right) and also pass the Luhn
        // check, from a first digit that cards start with.
        let number = "310104199003070149"
        #expect(BankCardRule.matches(in: number).count == 1)
        #expect(IDNumberRule.matches(in: number).count == 1)
        let result = found("证件 \(number)")
        #expect(result.map(\.0) == [.idNumber])
        #expect(result.map(\.1) == [number])
    }

    @Test("Digits that pass both checks of a phone number and of a card are a phone number")
    func phoneNumberIsNotACard() {
        // 86 and a mobile number: 13 digits, which pass the Luhn check too.
        let number = "8613812000000"
        #expect(BankCardRule.matches(in: number).count == 1)
        let result = found("电话 \(number)")
        #expect(result.map(\.0) == [.phoneNumber])
        #expect(result.map(\.1) == [number])
    }

    @Test("A phone number and a card number next to each other are both found")
    func neighbours() {
        let result = found("13812345678 6222021234567894")
        #expect(result.map(\.0) == [.phoneNumber, .bankCard])
    }

    @Test(
        "A token with digits in it is a secret and not a landline, though the digits would be one")
    func secretIsNotAPhoneNumber() {
        let token = "gh" + "p_0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        let result = found("GitHub Token \(token)")
        #expect(result.map(\.0) == [.secret])
        #expect(result.map(\.1) == [token])
        // The password of a phone is a password.
        #expect(found("password=13812345678").map(\.0) == [.secret])
    }

    @Test("The number of another country is a phone number, the secret next to it is a secret")
    func internationalAndSecret() {
        let text = "+1 (415) 555-0138 AKIA" + "IOSFODNN7EXAMPLE"
        #expect(found(text).map(\.0) == [.phoneNumber, .secret])
    }

    @Test("The name after a label is found with the other kinds, in the order of the text")
    func nameAndPhone() {
        let result = found("联系人：林晓宁 电话 13812345678")
        #expect(result.map(\.0) == [.name, .phoneNumber])
        #expect(result.map(\.1) == ["林晓宁", "13812345678"])
    }

    @Test("A text with nothing in it that is sensitive gives nothing")
    func nothing() {
        #expect(found("Total: 1,234.56 USD  Order #A12345  2024-01-31 18:30").isEmpty)
        #expect(found("").isEmpty)
    }

    @Test("A date given to the rules decides which ID numbers are found")
    func nowIsPassedOn() {
        let text = "110105204912310018"
        #expect(SensitiveRules.matches(in: text, now: Date(timeIntervalSince1970: 0)).isEmpty)
        #expect(
            SensitiveRules.matches(in: text, now: Date(timeIntervalSince1970: 2_600_000_000))
                .map(\.category) == [.idNumber])
    }
}
