import Foundation

/// The rules together: what in a string is sensitive text, and of what kind (F-103).
///
/// The rules read one string, the text of one line that the recognizer read, and know nothing of
/// the picture. A word like "手机号：" in front of a number is not part of what they find. What
/// is in a line of its own, with its label in another line, is not found here: `LabeledValues`
/// looks at the places of the lines.
enum SensitiveRules {
    /// The sensitive matches in `text`, in the order they are in it. Where the same digits are
    /// two things, one of them is what they are: digits inside a secret are a part of the secret
    /// and not a phone number, an ID number or a card number; and a bank card number that is
    /// really an ID number or a phone number is the ID number or the phone number.
    ///
    /// - Parameter now: What day it is, for the birth date inside an ID number.
    static func matches(in text: String, now: Date = .now) -> [SensitiveMatch] {
        let secrets = SecretRule.matches(in: text)
        let notInASecret = { (match: SensitiveMatch) in
            !secrets.contains { $0.range.overlaps(match.range) }
        }
        let phones = PhoneNumberRule.matches(in: text).filter(notInASecret)
        let ids = IDNumberRule.matches(in: text, now: now).filter(notInASecret)
        let taken = phones + ids
        let cards = BankCardRule.matches(in: text).filter { card in
            notInASecret(card) && !taken.contains { $0.range.overlaps(card.range) }
        }
        let all =
            secrets + taken + EmailRule.matches(in: text) + cards + AddressRule.matches(in: text)
            + NameRule.matches(in: text)
        return all.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
