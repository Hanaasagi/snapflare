import Foundation

@testable import SnapFlare

/// A `UserDefaults` suite of its own, so a test never reads or writes the user's real preferences.
/// Call `remove()` when the test is done.
struct TemporaryDefaults {
    let name = "io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: name)!
    }

    /// Deletes everything the test stored in the suite.
    func remove() {
        defaults.removePersistentDomain(forName: name)
    }
}
