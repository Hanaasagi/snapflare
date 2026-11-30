/// Bank card numbers (F-103): 13 to 19 digits that pass the Luhn check, written in one piece or in
/// groups of four with a space or a hyphen between them, the last group maybe shorter.
///
/// A random string of digits passes the check one time in ten, so two more conditions keep serial
/// numbers out: a card number does not start with 0, 1, 2 or 7 (the leading digits of the card
/// networks and of the banks of the mainland are 3, 4, 5, 6, 8 and 9), and it is not one digit
/// repeated. Orders that get through all of that are left to the user's eyes (F-103).
enum BankCardRule {
    private static let continuous = Pattern(#"(?<![0-9])[0-9]{13,19}(?![0-9])"#)
    private static let grouped = Pattern(
        #"(?<![0-9])[0-9]{4}(?:[ -][0-9]{4}){2,3}(?:[ -][0-9]{1,4})?(?![0-9])"#)

    private static let leadingDigits: Set<Int> = [3, 4, 5, 6, 8, 9]

    static func matches(in text: String) -> [SensitiveMatch] {
        let candidates = continuous.ranges(in: text) + grouped.ranges(in: text)
        return candidates.compactMap { range -> SensitiveMatch? in
            let digits = text[range].compactMap(\.wholeNumberValue)
            guard (13...19).contains(digits.count), let first = digits.first,
                leadingDigits.contains(first), Set(digits).count > 1, Luhn.isValid(digits)
            else { return nil }
            return SensitiveMatch(category: .bankCard, range: range)
        }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
