import Foundation

/// Postal addresses, Chinese and others (F-103), found by the system's address detector, which is
/// part of Foundation. Place names and institutions on their own ("海淀区", "上海交通大学") are not
/// addresses to it, which is what is wanted.
///
/// The detector sometimes stops one part short of the end of an address: where numbers and
/// the words for floor and room are written with spaces between them ("398 号 3 楼") it has left
/// the last word out. `extended(_:in:)` takes such words in again.
enum AddressRule {
    /// A part of an address that the detector may have left off: a number and then number, unit,
    /// building, floor or room, with spaces allowed, or only the word.
    private static let trailingPart = Pattern(#"(?:\s*[0-9]+)?\s*(?:单元|[号栋幢座楼层室])"#)

    /// Only ever used to find matches, which it may do from any thread.
    private static let detector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.address.rawValue)

    static func matches(in text: String) -> [SensitiveMatch] {
        guard let detector else { return [] }
        let whole = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: whole).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            return SensitiveMatch(category: .address, range: extended(range, in: text))
        }
    }

    /// `range` with the words for floor, room and the like that follow it in `text` taken in.
    /// A number only comes with the word after it: "…1号 3天内送达" ends at 号.
    static func extended(_ range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var end = range.upperBound
        // A handful of rounds is enough for "3 楼 1203 室"; a bound keeps a long run of them from
        // taking the rest of the line.
        for _ in 0..<8 {
            guard let part = trailingPart.range(startingAt: end, in: text) else { break }
            end = part.upperBound
        }
        return range.lowerBound..<end
    }
}
