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

    /// The range of the match that starts exactly at `index`, if the pattern matches there.
    func range(startingAt index: String.Index, in text: String) -> Range<String.Index>? {
        let rest = NSRange(index..., in: text)
        guard let match = expression.firstMatch(in: text, options: .anchored, range: rest) else {
            return nil
        }
        return Range(match.range, in: text)
    }
}
