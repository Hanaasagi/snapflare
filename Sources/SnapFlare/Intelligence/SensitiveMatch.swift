/// A piece of a string that a rule took for sensitive.
struct SensitiveMatch: Equatable, Sendable {
    let category: SensitiveCategory
    /// Where it is in the string the rule was given.
    let range: Range<String.Index>
}
