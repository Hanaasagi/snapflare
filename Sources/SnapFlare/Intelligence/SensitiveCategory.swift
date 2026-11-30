/// The kinds of sensitive text the automatic mosaic looks for (F-103). Five, and only plain text:
/// faces, names, plates and secrets are not in the first version.
enum SensitiveCategory: String, CaseIterable, Sendable {
    case phoneNumber
    case idNumber
    case email
    case bankCard
    case address
}
