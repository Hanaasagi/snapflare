import Foundation

/// Where the running copy of SnapFlare is, as far as installing it goes (F-016).
///
/// The app asks to be moved to Applications from two places only, the ones where it is plainly not
/// installed: a disk image, and the temporary place macOS makes up for an app that came from the
/// internet. Everywhere else it stays quiet: the build in `.build/app` runs every day for the
/// developer, and Downloads, Desktop and an external disk are the user's own choice.
enum InstallLocation: Equatable {
    /// In the Applications folder of the Mac.
    case applications
    /// In the Applications folder of this user.
    case userApplications
    /// macOS runs the app from a place it made up for it ("App Translocation"), because the app
    /// came from the internet and was not moved by Finder. The place is gone when the app quits.
    case translocated
    /// On a read-only volume under `/Volumes`: a disk image that was opened, and the app run from
    /// it without being dragged out. When the image is ejected, the app is gone.
    case mountedReadOnly
    /// Anywhere else.
    case other

    /// Where the app at `path` is. `home` is the home folder of the user, and `volumeIsReadOnly`
    /// says whether the volume the app is on cannot be written to.
    ///
    /// The place macOS makes up is found by its name, `AppTranslocation`: the function of the
    /// system that answers it (`SecTranslocateIsTranslocatedURL`) is private and is not used. A
    /// volume under `/Volumes` that can be written to is an external disk, or an image that was
    /// made to be written to, and does not count.
    static func classify(path: String, home: String, volumeIsReadOnly: Bool) -> InstallLocation {
        if path.contains("/AppTranslocation/") { return .translocated }
        if path.hasPrefix("/Applications/") { return .applications }
        let userApplications = (home.hasSuffix("/") ? home : home + "/") + "Applications/"
        if path.hasPrefix(userApplications) { return .userApplications }
        if path.hasPrefix("/Volumes/") && volumeIsReadOnly { return .mountedReadOnly }
        return .other
    }

    /// Whether the app asks to be moved to Applications when it is started from here. It is also
    /// the places where the permission guide does not appear (F-017): the app is not installed
    /// yet, and what the user allows in System Settings would be this copy, which is about to go.
    var asksToMove: Bool {
        self == .translocated || self == .mountedReadOnly
    }
}

/// Version numbers of the app, as `CFBundleShortVersionString` writes them: numbers with dots.
enum AppVersion {
    /// Whether `candidate` is a later version than `reference`. The numbers are compared one by
    /// one, so `1.10` is later than `1.9`, and a missing number is a zero, so `1.0` and `1.0.0`
    /// are the same version. Anything after the digits of a number (`1.0.0-beta`) is not read.
    static func isNewer(_ candidate: String, than reference: String) -> Bool {
        let left = numbers(of: candidate)
        let right = numbers(of: reference)
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func numbers(of version: String) -> [Int] {
        version.split(separator: ".", omittingEmptySubsequences: false).map { part in
            Int(part.prefix(while: { $0.isASCII && $0.isNumber })) ?? 0
        }
    }
}
