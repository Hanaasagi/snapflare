import Foundation

/// The names of the records of recent screenshots. See F-010 and ADR-015.
///
/// A name is the capture time in UTC down to the millisecond, a dash and eight random hex digits:
/// `20261121T093105042-9f3a7c1e`. Sorting names as text sorts the records by time, so the store
/// needs no index, and the random part keeps two shots of the same millisecond apart.
enum RecentID {
    private static let fields: Set<Calendar.Component> = [
        .year, .month, .day, .hour, .minute, .second,
    ]
    /// `yyyyMMdd'T'HHmmssSSS`, a dash, and eight hex digits.
    private static let length = 18 + 1 + 8

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// The name for a screenshot taken at `capturedAt`.
    ///
    /// - Parameter random: The source of the random part. Tests pass fixed numbers.
    static func make(
        capturedAt: Date,
        random: () -> UInt32 = { UInt32.random(in: .min ... .max) }
    ) -> String {
        // Whole milliseconds are worked out first, so a time like `.0419999` is `042`, not `041`.
        let milliseconds = Int((capturedAt.timeIntervalSince1970 * 1000).rounded())
        let seconds = Int((Double(milliseconds) / 1000).rounded(.down))
        let parts = utc.dateComponents(
            fields, from: Date(timeIntervalSince1970: TimeInterval(seconds)))
        let time = String(
            format: "%04d%02d%02dT%02d%02d%02d%03d",
            parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!, parts.second!,
            milliseconds - seconds * 1000)
        return time + "-" + String(format: "%08x", random())
    }

    /// The capture time a name carries, or nil when `name` is not the name of a record: wrong
    /// shape, upper-case hex digits, or a time that does not exist.
    static func date(of name: String) -> Date? {
        let text = Array(name.utf8)
        guard text.count == length, text[8] == UInt8(ascii: "T"), text[18] == UInt8(ascii: "-")
        else { return nil }
        let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        let hexLetters = UInt8(ascii: "a")...UInt8(ascii: "f")
        guard (0..<18).allSatisfy({ $0 == 8 || digits.contains(text[$0]) }),
            text[19...].allSatisfy({ digits.contains($0) || hexLetters.contains($0) })
        else { return nil }

        func number(_ range: Range<Int>) -> Int {
            text[range].reduce(0) { $0 * 10 + Int($1 - UInt8(ascii: "0")) }
        }
        let wanted = DateComponents(
            year: number(0..<4), month: number(4..<6), day: number(6..<8),
            hour: number(9..<11), minute: number(11..<13), second: number(13..<15))
        // `date(from:)` rolls an impossible time over, such as the 31st of November. Reading the
        // fields back and comparing them is how those are found.
        let calendar = utc
        guard let date = calendar.date(from: wanted) else { return nil }
        let found = calendar.dateComponents(fields, from: date)
        guard found.year == wanted.year, found.month == wanted.month, found.day == wanted.day,
            found.hour == wanted.hour, found.minute == wanted.minute,
            found.second == wanted.second
        else { return nil }
        return date + TimeInterval(number(15..<18)) / 1000
    }
}
