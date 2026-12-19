import Foundation

/// What the permission guide says and offers on a given macOS (F-017). A pure function of the
/// version of the system, so that its boundaries are tested and not guessed at on a Mac that has
/// them. Only the major and the minor number count: a patch release does not change a window.
struct PermissionGuideVersion: Equatable {
    /// Whether, to a user who does not find the app in the list, the guide says to drag it in.
    /// That is so up to macOS 27.2. From 27.3 on, developers report that Apple took the drag out
    /// of some of the lists, this one among them. That is a report and not something that was
    /// tried (there was no Mac with 27.3), and if it is wrong nothing is lost: the plus button
    /// works on every version, and it is what the guide says when it does not offer the drag.
    let offersDrag: Bool
    /// Whether the permission has the name of macOS 15 and later, "Screen & System Audio
    /// Recording", and a second list under the first, "System Audio Recording Only", that the
    /// guide must not send the user to. Before 15 it is "Screen Recording", and there is one list.
    let hasAudioOnlyList: Bool
    /// Whether the guide adds a line for the case that the deep link did not reach the list (27.3
    /// and later, where it is not known where the link goes).
    let addsFallbackNote: Bool

    init(majorVersion: Int, minorVersion: Int) {
        let version = (majorVersion, minorVersion)
        offersDrag = version <= (27, 2)
        hasAudioOnlyList = version >= (15, 0)
        addsFallbackNote = version >= (27, 3)
    }

    init(_ version: OperatingSystemVersion) {
        self.init(majorVersion: version.majorVersion, minorVersion: version.minorVersion)
    }

    /// The guide for the system this runs on.
    static var current: PermissionGuideVersion {
        PermissionGuideVersion(ProcessInfo.processInfo.operatingSystemVersion)
    }
}
