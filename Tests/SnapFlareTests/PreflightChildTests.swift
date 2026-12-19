import Foundation
import Testing

@testable import SnapFlare

@Suite("PreflightChild")
struct PreflightChildTests {
    /// An executable in `folder` that runs `body` as a shell script, standing in for a copy of the
    /// app. It ends with status 3 when it is not started with `--preflight`.
    private func fakeApp(
        _ body: String, in folder: TemporaryFolder, name: String = "fake-app"
    ) throws -> URL {
        let url = folder.url.appendingPathComponent(name)
        let script = "#!/bin/sh\n[ \"$1\" = \"--preflight\" ] || exit 3\n\(body)\n"
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    @Test("a copy that prints that the permission is there says yes")
    func yes() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = try fakeApp("echo preflight=true", in: folder)
        #expect(PreflightChild.isAllowed(executable: app))
    }

    @Test("a copy that prints that there is none says no")
    func no() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = try fakeApp("echo preflight=false", in: folder)
        #expect(!PreflightChild.isAllowed(executable: app))
    }

    @Test("a copy that prints something else says no")
    func garbage() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        #expect(
            !PreflightChild.isAllowed(
                executable: try fakeApp("echo hello", in: folder, name: "a")))
        #expect(
            !PreflightChild.isAllowed(
                executable: try fakeApp("echo preflight=maybe", in: folder, name: "b")))
        #expect(!PreflightChild.isAllowed(executable: try fakeApp("true", in: folder, name: "c")))
    }

    @Test("a copy that prints yes and then fails says no")
    func failing() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = try fakeApp("echo preflight=true\nexit 1", in: folder)
        #expect(!PreflightChild.isAllowed(executable: app))
    }

    @Test("a copy that is slow but in time is heard")
    func slowButInTime() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = try fakeApp("sleep 0.3\necho preflight=true", in: folder)
        #expect(PreflightChild.isAllowed(executable: app, timeout: 5))
    }

    @Test("a copy that does not answer in time says no, and is stopped")
    func tooSlow() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let app = try fakeApp("exec sleep 30", in: folder)
        let started = Date()
        #expect(!PreflightChild.isAllowed(executable: app, timeout: 0.5))
        // Stopped, and not waited for.
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test("an executable that is not there, or none, says no")
    func notThere() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        #expect(!PreflightChild.isAllowed(executable: folder.url.appendingPathComponent("nothing")))
        #expect(!PreflightChild.isAllowed(executable: nil))
    }

    @Test("a copy is given three seconds to answer")
    func timeout() {
        #expect(PreflightChild.timeout == 3)
    }
}
