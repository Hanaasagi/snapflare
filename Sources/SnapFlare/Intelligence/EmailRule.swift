/// Email addresses (F-103): what is before the @, a domain, and a last part of at least two
/// letters. The match is the address itself, without `mailto:` or the angle brackets round it.
enum EmailRule {
    private static let address = Pattern(
        #"[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}"#)

    static func matches(in text: String) -> [SensitiveMatch] {
        address.ranges(in: text).map { SensitiveMatch(category: .email, range: $0) }
    }
}
