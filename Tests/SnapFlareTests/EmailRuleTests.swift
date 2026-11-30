import Testing

@testable import SnapFlare

struct EmailRuleTests {
    private func found(_ text: String) -> [String] {
        EmailRule.matches(in: text).texts(in: text)
    }

    @Test(
        "An email address is found in the forms people write",
        arguments: [
            "a@b.co", "zhang.san@example.com", "first.last+tag@example.com",
            "user_name@mail.example.org", "Wang-Wu@Example.COM", "x%y@sub.domain.example.cn",
            "user@my-mail.example.com",
        ])
    func forms(_ address: String) {
        #expect(found("邮箱：\(address)，谢谢") == [address])
    }

    @Test("A full stop or a comma at the end of a sentence is not part of the address")
    func punctuation() {
        #expect(found("Write to user@example.com.") == ["user@example.com"])
        #expect(found("Write to user@example.com, or call") == ["user@example.com"])
        #expect(found("请发到 user@example.com。谢谢") == ["user@example.com"])
    }

    @Test("An address does not start with a mark, and what is in front of it is not part of it")
    func leadingMarks() {
        #expect(found("-.user@example.com") == ["user@example.com"])
        #expect(found("<user@example.com>") == ["user@example.com"])
    }

    @Test("Every address of a text is found")
    func severalAddresses() {
        #expect(found("a@one.com; b@two.org") == ["a@one.com", "b@two.org"])
    }

    @Test(
        "What is not an address is left alone",
        arguments: [
            "@handle", "name@", "name@localhost", "a@b", "a@b.c", "name @ example.com", "2024@2025",
            "user@example.123", "example.com", "www.example.com",
        ])
    func notAddresses(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("The match is of the category email")
    func category() {
        #expect(EmailRule.matches(in: "a@b.co").map(\.category) == [.email])
    }
}
