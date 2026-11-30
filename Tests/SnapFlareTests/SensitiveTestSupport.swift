@testable import SnapFlare

extension [SensitiveMatch] {
    /// What each match is in `text`, in the order of the matches.
    func texts(in text: String) -> [String] {
        map { String(text[$0.range]) }
    }
}
