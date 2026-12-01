import Foundation

/// A regular expression that is compiled once and then finds ranges in strings.
///
/// The rules keep theirs in static properties, and use them from any thread: a compiled
/// expression does not change.
struct Pattern: Sendable {
    private let expression: NSRegularExpression

    /// - Parameter pattern: A constant of the program, so one that does not compile is a
    ///   mistake in the program, which the tests of every rule would show.
    init(_ pattern: String) {
        expression = try! NSRegularExpression(pattern: pattern)
    }

    /// Where the pattern matches in `text`, in order, not overlapping.
    func ranges(in text: String) -> [Range<String.Index>] {
        let whole = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: whole).compactMap { Range($0.range, in: text) }
    }

    /// Where capture group `group` matches in `text`, one range for each match of the pattern
    /// that has the group in it: for the patterns whose match is a word and what follows it, when
    /// only what follows is wanted.
    func ranges(in text: String, group: Int) -> [Range<String.Index>] {
        let whole = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: whole).compactMap { match in
            guard group < match.numberOfRanges else { return nil }
            return Range(match.range(at: group), in: text)
        }
    }

    /// The range of the match that starts exactly at `index`, if the pattern matches there.
    func range(startingAt index: String.Index, in text: String) -> Range<String.Index>? {
        let rest = NSRange(index..., in: text)
        guard let match = expression.firstMatch(in: text, options: .anchored, range: rest) else {
            return nil
        }
        return Range(match.range, in: text)
    }

    /// Whether the pattern matches anywhere in `text`; a pattern that is for a whole text starts
    /// with `^` and ends with `$`.
    func isMatch(_ text: String) -> Bool {
        let whole = NSRange(text.startIndex..., in: text)
        return expression.firstMatch(in: text, range: whole) != nil
    }
}

extension [Range<String.Index>] {
    /// The ranges from the first in the text to the last, where those that overlap or touch are
    /// made one: what two ways of looking found twice is found once.
    func united() -> [Range<String.Index>] {
        var result: [Range<String.Index>] = []
        for range in sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] =
                    last.lowerBound..<Swift.max(last.upperBound, range.upperBound)
            } else {
                result.append(range)
            }
        }
        return result
    }
}
