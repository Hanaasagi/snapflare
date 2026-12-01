/// The kinds of sensitive text the automatic mosaic looks for (F-103), and only plain text: faces,
/// plates and whatever is not text are not in it. The first five are what the first version
/// looked for; the owner of the product asked for secrets and names after his first look at it on
/// a page of his own (L4, 2026-12-01).
enum SensitiveCategory: String, CaseIterable, Sendable {
    case phoneNumber
    case idNumber
    case email
    case bankCard
    case address
    /// Keys, tokens and passwords.
    case secret
    /// The name of a person, found by the label beside it.
    case name
}
