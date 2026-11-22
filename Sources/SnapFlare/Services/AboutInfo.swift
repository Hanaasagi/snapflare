import Foundation

/// What the About page says about the app: the version and the build number of the bundle.
struct AboutInfo: Equatable {
    /// `CFBundleShortVersionString`, when the bundle has one.
    let version: String?
    /// `CFBundleVersion`, when the bundle has one.
    let build: String?

    /// - Parameter infoDictionary: The contents of the Info.plist; nil for a bare executable,
    ///   such as the one `swift run` starts, which has none.
    init(infoDictionary: [String: Any]?) {
        version = Self.text(infoDictionary?["CFBundleShortVersionString"])
        build = Self.text(infoDictionary?["CFBundleVersion"])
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
