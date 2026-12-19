import Foundation
import Testing

@testable import SnapFlare

/// Where the running app is, and what it does about it (F-016): it asks to be moved from a disk
/// image and from the place macOS makes up, and from nowhere else.
@Suite("InstallLocation")
struct InstallLocationTests {
    private static let home = "/Users/someone"

    struct Place: Sendable, CustomTestStringConvertible {
        let path: String
        let volumeIsReadOnly: Bool
        let expected: InstallLocation
        var testDescription: String { "\(path) (read-only: \(volumeIsReadOnly))" }
    }

    private static let places: [Place] = [
        // The Applications folders: not asked about.
        Place(
            path: "/Applications/SnapFlare.app", volumeIsReadOnly: false, expected: .applications),
        Place(
            path: "/Applications/Utilities/SnapFlare.app", volumeIsReadOnly: false,
            expected: .applications),
        Place(
            path: "/Users/someone/Applications/SnapFlare.app", volumeIsReadOnly: false,
            expected: .userApplications),
        // Another user's Applications folder is not this user's.
        Place(
            path: "/Users/other/Applications/SnapFlare.app", volumeIsReadOnly: false,
            expected: .other),
        // A folder that only starts like Applications.
        Place(path: "/ApplicationsOld/SnapFlare.app", volumeIsReadOnly: false, expected: .other),
        Place(
            path: "/Users/someone/Downloads/Applications/SnapFlare.app", volumeIsReadOnly: false,
            expected: .other),
        // A disk image that was opened: asked about.
        Place(
            path: "/Volumes/SnapFlare/SnapFlare.app", volumeIsReadOnly: true,
            expected: .mountedReadOnly),
        Place(
            path: "/Volumes/SnapFlare 1/SnapFlare.app", volumeIsReadOnly: true,
            expected: .mountedReadOnly),
        // A folder of the image that is called Applications is still the image.
        Place(
            path: "/Volumes/SnapFlare/Applications/SnapFlare.app", volumeIsReadOnly: true,
            expected: .mountedReadOnly),
        // A volume that can be written to, an external disk or an image made for it: not asked.
        Place(
            path: "/Volumes/SnapFlare/SnapFlare.app", volumeIsReadOnly: false, expected: .other),
        Place(
            path: "/Volumes/Backup/Apps/SnapFlare.app", volumeIsReadOnly: false, expected: .other),
        // The place macOS makes up: asked about, read-only or not.
        Place(
            path: "/private/var/folders/ab/cd/T/AppTranslocation/6F1D-04/d/SnapFlare.app",
            volumeIsReadOnly: false, expected: .translocated),
        Place(
            path: "/private/var/folders/ab/cd/T/AppTranslocation/6F1D-04/d/SnapFlare.app",
            volumeIsReadOnly: true, expected: .translocated),
        // The developer's build, and the places a user puts a download: not asked.
        Place(
            path: "/Users/someone/Project/snapflare/.build/app/SnapFlare.app",
            volumeIsReadOnly: false, expected: .other),
        Place(
            path: "/Users/someone/Downloads/SnapFlare.app", volumeIsReadOnly: false,
            expected: .other),
        Place(
            path: "/Users/someone/Desktop/SnapFlare.app", volumeIsReadOnly: false, expected: .other),
        Place(path: "/tmp/SnapFlare.app", volumeIsReadOnly: false, expected: .other),
    ]

    @Test(
        "each place is told apart: only an image and the made-up place are asked about",
        arguments: places)
    func classification(place: Place) {
        let found = InstallLocation.classify(
            path: place.path, home: Self.home, volumeIsReadOnly: place.volumeIsReadOnly)

        #expect(found == place.expected)
    }

    @Test("the volume is read as the system says, and a volume that cannot be read is writable")
    func readsTheVolume() {
        let image = URL(fileURLWithPath: "/Volumes/SnapFlare/SnapFlare.app")
        let home = URL(fileURLWithPath: Self.home)
        #expect(
            InstallLocation.of(image, home: home, volumeIsReadOnly: { _ in true })
                == .mountedReadOnly)
        #expect(InstallLocation.of(image, home: home, volumeIsReadOnly: { _ in false }) == .other)
        // Not being able to read it must never make the app ask.
        #expect(InstallLocation.of(image, home: home, volumeIsReadOnly: { _ in nil }) == .other)
    }

    @Test("the real system is asked about an app that is not there, and does not make it ask")
    func notThereAtAll() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapflare-no-such-folder-\(UUID().uuidString)")
            .appendingPathComponent("SnapFlare.app")
        #expect(InstallLocation.of(missing) == .other)
    }

    @Test("a home folder that is written with a slash at the end is the same home folder")
    func homeWithASlash() {
        let found = InstallLocation.classify(
            path: "/Users/someone/Applications/SnapFlare.app", home: "/Users/someone/",
            volumeIsReadOnly: false)

        #expect(found == .userApplications)
    }

    @Test("only the image and the made-up place ask to be moved")
    func whoAsks() {
        #expect(InstallLocation.mountedReadOnly.asksToMove)
        #expect(InstallLocation.translocated.asksToMove)
        #expect(!InstallLocation.applications.asksToMove)
        #expect(!InstallLocation.userApplications.asksToMove)
        #expect(!InstallLocation.other.asksToMove)
    }

    @Test("a real folder on this Mac's disk is not asked about")
    func realFolder() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = folder.url.appendingPathComponent("SnapFlare.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

        #expect(InstallLocation.of(app) == .other)
    }

    @Test("a real folder with the name macOS gives its made-up place is that place")
    func realMadeUpPlace() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = folder.url.appendingPathComponent("AppTranslocation/6F1D/d/SnapFlare.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

        #expect(InstallLocation.of(app) == .translocated)
    }

    @Test("the Applications folders are found from the path, whether or not the app is there")
    func applicationsFolders() {
        let home = URL(fileURLWithPath: "/Users/nobody-snapflare-test")

        #expect(
            InstallLocation.of(URL(fileURLWithPath: "/Applications/Nope-snapflare-test.app"))
                == .applications)
        #expect(
            InstallLocation.of(
                home.appendingPathComponent("Applications/Nope.app"), home: home)
                == .userApplications)
    }

    @Test("the build that the developer runs is not asked about")
    func theDevelopersBuild() {
        let build = URL(
            fileURLWithPath: "/Users/someone/Project/snapflare/.build/app/SnapFlare.app")

        #expect(InstallLocation.of(build, home: URL(fileURLWithPath: Self.home)) == .other)
    }
}

@Suite("AppVersion")
struct AppVersionTests {
    struct Pair: Sendable, CustomTestStringConvertible {
        let candidate: String
        let reference: String
        let newer: Bool
        var testDescription: String { "\(candidate) after \(reference): \(newer)" }
    }

    private static let pairs: [Pair] = [
        Pair(candidate: "0.2.0", reference: "0.1.0", newer: true),
        Pair(candidate: "0.1.0", reference: "0.2.0", newer: false),
        Pair(candidate: "0.1.0", reference: "0.1.0", newer: false),
        // The numbers are numbers, not words: 10 is more than 9.
        Pair(candidate: "1.10.0", reference: "1.9.0", newer: true),
        Pair(candidate: "1.9.0", reference: "1.10.0", newer: false),
        Pair(candidate: "10", reference: "9", newer: true),
        // A number that is not there is a zero.
        Pair(candidate: "1.0", reference: "1.0.0", newer: false),
        Pair(candidate: "1.0.0", reference: "1.0", newer: false),
        Pair(candidate: "1.0.1", reference: "1.0", newer: true),
        Pair(candidate: "1.0", reference: "1.0.1", newer: false),
        // Words after the digits are not read, and a part that has no digits is a zero.
        Pair(candidate: "1.0.0-beta", reference: "1.0.0", newer: false),
        Pair(candidate: "1.1-beta", reference: "1.0.9", newer: true),
        Pair(candidate: "x", reference: "0", newer: false),
        Pair(candidate: "", reference: "0.0.1", newer: false),
        Pair(candidate: "0.0.1", reference: "", newer: true),
    ]

    @Test("versions are compared number by number", arguments: pairs)
    func comparing(pair: Pair) {
        #expect(AppVersion.isNewer(pair.candidate, than: pair.reference) == pair.newer)
    }
}
