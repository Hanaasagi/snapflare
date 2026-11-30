import Foundation

/// The five rules together: what in a string is sensitive text, and of what kind (F-103).
///
/// The rules read one string, the text of one line that the recognizer read, and know nothing of
/// the picture. A word like "手机号：" in front of a number is not part of what they find.
enum SensitiveRules {
    /// The sensitive matches in `text`, in the order they are in it. Where a bank card number is
    /// really an ID number or a phone number (digits that pass both checks), the ID number or the
    /// phone number is what it is.
    ///
    /// - Parameter now: What day it is, for the birth date inside an ID number.
    static func matches(in text: String, now: Date = .now) -> [SensitiveMatch] {
        let phones = PhoneNumberRule.matches(in: text)
        let ids = IDNumberRule.matches(in: text, now: now)
        let taken = phones + ids
        let cards = BankCardRule.matches(in: text).filter { card in
            !taken.contains { $0.range.overlaps(card.range) }
        }
        let all = taken + EmailRule.matches(in: text) + cards + AddressRule.matches(in: text)
        return all.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
