/// What tells that a text is the name of a person (F-103, ADR-029).
///
/// A name has no form that a rule could know. It is asked of a value that the layout says is one,
/// never of the text of a page at large: a name in a chat, or one that nothing labels, stays as it
/// is. What answers is injected, so that a test does not depend on what a machine has installed.
protocol NameRecognizing: Sendable {
    /// Whether `text`, taken as a whole, is the name of a person.
    func isPersonalName(_ text: String) -> Bool
}

/// The recognizer for when there is none: nothing is a name, which is how the recognition was before
/// names were asked of the values.
struct NoNames: NameRecognizing {
    func isPersonalName(_ text: String) -> Bool { false }
}
