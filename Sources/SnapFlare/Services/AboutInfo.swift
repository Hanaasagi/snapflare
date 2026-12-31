import Foundation

/// What the About page says about the app: the version, the build number and the source commit.
struct AboutInfo: Equatable {
    /// `CFBundleShortVersionString`, when the bundle has one.
    let version: String?
    /// `CFBundleVersion`, when the bundle has one.
    let build: String?
    /// `SnapFlareGitCommit`, the short commit the build was made from (with `-dirty` when the tree
    /// had uncommitted work). Written by `scripts/build.sh`; a bare executable has none.
    let commit: String?

    /// - Parameter infoDictionary: The contents of the Info.plist; nil for a bare executable,
    ///   such as the one `swift run` starts, which has none.
    init(infoDictionary: [String: Any]?) {
        version = Self.text(infoDictionary?["CFBundleShortVersionString"])
        build = Self.text(infoDictionary?["CFBundleVersion"])
        commit = Self.text(infoDictionary?["SnapFlareGitCommit"])
    }

    /// The version and the build, or nil unless both are known.
    var numbers: (version: String, build: String)? {
        guard let version, let build else { return nil }
        return (version, build)
    }

    /// The running app.
    static var live: AboutInfo { AboutInfo(infoDictionary: Bundle.main.infoDictionary) }

    private static func text(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        return text
    }
}
