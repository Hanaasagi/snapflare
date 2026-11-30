/// Phone numbers: mainland mobile numbers, and landlines with their area code (F-103).
///
/// The system's phone number detector is not used: it takes timestamps, serial numbers, QQ
/// numbers and dates for phone numbers. These patterns are strict about the number of digits,
/// and a number never starts or ends in the middle of a longer run of digits.
enum PhoneNumberRule {
    /// 11 digits, 1 and then 3 to 9: in one piece, or as 3-4-4 with a space or a hyphen between
    /// the parts; with or without +86 or 86 in front.
    private static let mobile = Pattern(
        #"(?<![0-9])(?:(?:\+|＋)?86[ -]?)?1[3-9][0-9][ -]?[0-9]{4}[ -]?[0-9]{4}(?![0-9])"#)

    /// A 3 or 4 digit area code that starts with 0, in parentheses or not, and then 7 or 8 digits,
    /// with a space or a hyphen between them or without. 400 and 800 numbers do not start with 0.
    private static let landline = Pattern(
        #"(?<![0-9])(?:0[1-9][0-9]{1,2}|\(0[1-9][0-9]{1,2}\))[ -]?[0-9]{7,8}(?![0-9])"#)

    static func matches(in text: String) -> [SensitiveMatch] {
        let found = mobile.ranges(in: text) + landline.ranges(in: text)
        return found.map { SensitiveMatch(category: .phoneNumber, range: $0) }
            .sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
