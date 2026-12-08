/// One reason to cover a place in a picture (F-103, ADR-029): what kind of reason it is, and how
/// much it counts.
///
/// A place is covered when its reasons add up to the threshold. The weights are fixed and not
/// settings: they say that a rule that found the text has no need of anything else, that where a
/// value is on the page is never enough on its own, and that a value needs one thing more than
/// its place to be covered. Each kind counts once, however often it is found.
enum Evidence: CaseIterable, Sendable {
    /// A rule found the text to be of a form of its own: a number whose check digit is right, an
    /// email address, a key that begins as keys do.
    case form
    /// The layout says that the place is a value: it is where the value of a key is.
    case position
    /// The key of the value says what it is: "手机号码", "Secret Key".
    case hint
    /// The whole value is the name of a person.
    case person
    /// The characters of the value are those of a credential.
    case shape

    /// How much the reason counts, in tenths, so that sums are exact.
    var weight: Int {
        switch self {
        case .form: 10
        case .position: 4
        case .hint, .person, .shape: 6
        }
    }

    /// What the weights of the reasons for a place have to add up to for it to be covered.
    static let threshold = 10

    /// What the weights of `evidence` add up to.
    static func total(of evidence: Set<Evidence>) -> Int {
        evidence.reduce(0) { $0 + $1.weight }
    }

    /// Whether `evidence` is enough to cover a place.
    static func suffices(_ evidence: Set<Evidence>) -> Bool {
        total(of: evidence) >= threshold
    }
}
