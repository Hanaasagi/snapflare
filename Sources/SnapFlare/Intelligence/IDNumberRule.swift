import Foundation

/// Mainland resident ID numbers with 18 characters (F-103), told from any other 18 digits by what
/// the standard (GB 11643) says: the birth date inside is a real day, and the last character is
/// the check character of the first 17.
///
/// The 15 digit numbers of before 1999 and numbers written with spaces or hyphens are not looked
/// for: they are rare, and a 15 digit string is too often something else.
enum IDNumberRule {
    /// 6 digits of the region, the birth date as yyyyMMdd, 3 digits of order, and the check
    /// character; not in the middle of a longer run of digits.
    private static let shape = Pattern(
        #"(?<![0-9])[1-9][0-9]{5}(?:19|20)[0-9]{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12][0-9]|3[01])[0-9]{3}[0-9Xx](?![0-9])"#
    )

    private static let weights = [7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2]
    private static let checkCharacters = Array("10X98765432")

    /// - Parameter now: What day it is; nobody is born after it.
    static func matches(in text: String, now: Date = .now) -> [SensitiveMatch] {
        shape.ranges(in: text).compactMap { range in
            isValid(String(text[range]), now: now)
                ? SensitiveMatch(category: .idNumber, range: range) : nil
        }
    }

    /// Whether `candidate`, 18 characters of the shape above (so born in 1900 or later), has a
    /// birth date that is a day of the calendar and not after `now`, and the right check
    /// character.
    static func isValid(_ candidate: String, now: Date) -> Bool {
        let characters = Array(candidate.uppercased())
        guard characters.count == 18 else { return false }
        let digits = characters.prefix(17).compactMap(\.wholeNumberValue)
        guard digits.count == 17 else { return false }

        let sum = zip(digits, weights).reduce(0) { $0 + $1.0 * $1.1 }
        guard checkCharacters[sum % 11] == characters[17] else { return false }

        return isBirthDate(
            year: digits[6] * 1000 + digits[7] * 100 + digits[8] * 10 + digits[9],
            month: digits[10] * 10 + digits[11], day: digits[12] * 10 + digits[13], now: now)
    }

    private static func isBirthDate(year: Int, month: Int, day: Int, now: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day))
        else { return false }
        // A date that is not a day of the calendar (the 30th of February) comes back as another.
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return false }
        return date <= now
    }
}
