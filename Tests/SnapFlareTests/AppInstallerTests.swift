import Darwin
import Foundation
import Testing

@testable import SnapFlare

/// The copy to Applications (F-016), on real folders in the temporary directory with small signed
/// apps, with the real `ditto` and `codesign`. The Applications folder is a folder of the test.
@Suite("AppInstaller")
struct AppInstallerTests {
    /// A folder to stand for Applications, and a place for the app to be copied from.
    private struct Setup {
        let root: TemporaryFolder
        let applications: URL
        let source: URL
        let destination: URL

        init(sourceVersion: String = "1.0.0") throws {
            root = try TemporaryFolder()
            applications = root.url.appendingPathComponent("Applications", isDirectory: true)
            try FileManager.default.createDirectory(
                at: applications, withIntermediateDirectories: true)
            source = root.url.appendingPathComponent("image/SnapFlare.app", isDirectory: true)
            destination = applications.appendingPathComponent("SnapFlare.app", isDirectory: true)
            try FakeApp.make(at: source, version: sourceVersion, marker: "new")
        }

        var installer: AppInstaller { AppInstaller(destination: destination) }

        /// What is in the Applications folder, staging copies included.
        func names() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: applications.path).sorted()
        }

        func remove() {
            // Gives back what a test took away, so that the folder can be deleted.
            _ = chflags(destination.path, 0)
            _ = chmod(applications.path, 0o755)
            root.remove()
        }
    }

    @Test("a first copy is whole: signed, with its links and attributes, and nothing left over")
    func firstCopy() throws {
        let setup = try Setup()
        defer { setup.remove() }

        let installed = try setup.installer.install(setup.source)

        #expect(installed == setup.destination)
        #expect(try setup.names() == ["SnapFlare.app"])
        #expect(FakeApp.isSigned(setup.destination))
        #expect(FakeApp.marker(of: setup.destination) == "new")
        #expect(FakeApp.linkTarget(of: setup.destination) == "marker.txt")
        #expect(FakeApp.attribute(of: setup.destination) == FakeApp.attributeValue)
        #expect(AppInstaller.version(ofAppAt: setup.destination) == "1.0.0")
    }

    @Test("the app that was copied from is left as it was")
    func sourceIsUntouched() throws {
        let setup = try Setup()
        defer { setup.remove() }

        try setup.installer.install(setup.source)

        #expect(FakeApp.isSigned(setup.source))
        #expect(FakeApp.marker(of: setup.source) == "new")
    }

    @Test("an older copy is replaced, and nothing of it is left")
    func replacesAnOlderCopy() throws {
        let setup = try Setup(sourceVersion: "1.1.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.0.0", marker: "old")
        try "old only".write(
            to: setup.destination.appendingPathComponent("Contents/Resources/old-only.txt"),
            atomically: true, encoding: .utf8)

        try setup.installer.install(setup.source)

        #expect(FakeApp.marker(of: setup.destination) == "new")
        #expect(AppInstaller.version(ofAppAt: setup.destination) == "1.1.0")
        #expect(
            !FileManager.default.fileExists(
                atPath: setup.destination.appendingPathComponent("Contents/Resources/old-only.txt")
                    .path))
        #expect(FakeApp.isSigned(setup.destination))
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("the same version is replaced too, so that a copy that went wrong can be put right")
    func replacesTheSameVersion() throws {
        let setup = try Setup(sourceVersion: "1.0.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.0.0", marker: "old")

        try setup.installer.install(setup.source)

        #expect(FakeApp.marker(of: setup.destination) == "new")
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("a newer copy is not replaced by an older one, and nothing is touched")
    func keepsANewerCopy() throws {
        let setup = try Setup(sourceVersion: "1.0.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.2.0", marker: "newer")

        #expect(throws: AppInstaller.Failure.newerInstalled(version: "1.2.0")) {
            try setup.installer.install(setup.source)
        }

        #expect(FakeApp.marker(of: setup.destination) == "newer")
        #expect(AppInstaller.version(ofAppAt: setup.destination) == "1.2.0")
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("a version is compared as numbers: 1.10 is later than 1.9")
    func versionsAreNumbers() throws {
        let setup = try Setup(sourceVersion: "1.9.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.10.0", marker: "newer")

        #expect(throws: AppInstaller.Failure.newerInstalled(version: "1.10.0")) {
            try setup.installer.install(setup.source)
        }
    }

    @Test("a folder that cannot be written to is only said so, and nothing is made")
    func notWritable() throws {
        let setup = try Setup()
        defer { setup.remove() }
        #expect(chmod(setup.applications.path, 0o555) == 0)

        #expect(throws: AppInstaller.Failure.notWritable) {
            try setup.installer.install(setup.source)
        }

        #expect(try setup.names().isEmpty)
    }

    @Test("a folder that is not there cannot be written to")
    func folderIsMissing() throws {
        let setup = try Setup()
        defer { setup.remove() }
        let installer = AppInstaller(
            destination: setup.root.url.appendingPathComponent("Nowhere/SnapFlare.app"))

        #expect(throws: AppInstaller.Failure.notWritable) {
            try installer.install(setup.source)
        }
    }

    @Test("a copy that cannot be made leaves the copy that is there, and no staging")
    func copyFails() throws {
        let setup = try Setup(sourceVersion: "1.1.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.0.0", marker: "old")
        let unreadable = setup.source.appendingPathComponent(FakeApp.markerFile)
        #expect(chmod(unreadable.path, 0) == 0)
        defer { _ = chmod(unreadable.path, 0o644) }

        let failure = #expect(throws: AppInstaller.Failure.self) {
            try setup.installer.install(setup.source)
        }

        guard case .copyFailed(let reason)? = failure else {
            Issue.record("the failure was \(String(describing: failure))")
            return
        }
        #expect(!reason.isEmpty)
        #expect(FakeApp.marker(of: setup.destination) == "old")
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("an app that is not there cannot be copied")
    func sourceIsMissing() throws {
        let setup = try Setup()
        defer { setup.remove() }

        #expect(throws: AppInstaller.Failure.self) {
            try setup.installer.install(setup.root.url.appendingPathComponent("Nothing.app"))
        }

        #expect(try setup.names().isEmpty)
    }

    @Test("a copy whose signature is not whole is not put in place, and the old copy stays")
    func signatureIsBroken() throws {
        let setup = try Setup(sourceVersion: "1.1.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.0.0", marker: "old")
        try FakeApp.tamper(setup.source)

        #expect(throws: AppInstaller.Failure.signatureInvalid) {
            try setup.installer.install(setup.source)
        }

        #expect(FakeApp.marker(of: setup.destination) == "old")
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("an app that is not signed at all is not put in place")
    func notSigned() throws {
        let setup = try Setup()
        defer { setup.remove() }
        let unsigned = setup.root.url.appendingPathComponent("unsigned/SnapFlare.app")
        try FakeApp.make(at: unsigned, version: "1.0.0", signed: false)

        #expect(throws: AppInstaller.Failure.signatureInvalid) {
            try setup.installer.install(unsigned)
        }

        #expect(try setup.names().isEmpty)
    }

    @Test("when the old copy cannot be replaced it stays, and the staging is removed")
    func replaceFails() throws {
        let setup = try Setup(sourceVersion: "1.1.0")
        defer { setup.remove() }
        try FakeApp.make(at: setup.destination, version: "1.0.0", marker: "old")
        // An item that is marked immutable cannot be renamed or removed.
        #expect(chflags(setup.destination.path, UInt32(UF_IMMUTABLE)) == 0)

        let failure = #expect(throws: AppInstaller.Failure.self) {
            try setup.installer.install(setup.source)
        }

        guard case .copyFailed(let reason)? = failure else {
            Issue.record("the failure was \(String(describing: failure))")
            return
        }
        #expect(!reason.isEmpty)
        #expect(FakeApp.marker(of: setup.destination) == "old")
        #expect(try setup.names() == ["SnapFlare.app"])
    }

    @Test("the version is read from the Info.plist, and is nil when there is none")
    func versionReading() throws {
        let setup = try Setup(sourceVersion: "3.4.5")
        defer { setup.remove() }

        #expect(AppInstaller.version(ofAppAt: setup.source) == "3.4.5")
        #expect(
            AppInstaller.version(ofAppAt: setup.root.url.appendingPathComponent("Nothing.app"))
                == nil)
        let empty = setup.root.url.appendingPathComponent("Empty.app")
        try FileManager.default.createDirectory(
            at: empty.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(
            to: empty.appendingPathComponent("Contents/Info.plist"))
        #expect(AppInstaller.version(ofAppAt: empty) == nil)
    }

    @Test("installing twice in a row works, and the second replaces the first")
    func twice() throws {
        let setup = try Setup()
        defer { setup.remove() }

        try setup.installer.install(setup.source)
        try setup.installer.install(setup.source)

        #expect(try setup.names() == ["SnapFlare.app"])
        #expect(FakeApp.isSigned(setup.destination))
    }
}
