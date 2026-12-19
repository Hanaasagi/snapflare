import Darwin
import Foundation
import Testing

@testable import SnapFlare

/// The lock that lets one copy of the app run at a time (F-018, ADR-052), with real files and
/// real second processes. Everything is in a folder made for the test; the lock file of the app
/// is never touched.
@Suite("InstanceLock")
struct InstanceLockTests {
    private static let bundleIdentifier = "io.github.hanaasagi.snapflare.tests"

    private func file(in folder: TemporaryFolder) -> URL {
        InstanceLock.file(inApplicationSupport: folder.url, bundleIdentifier: Self.bundleIdentifier)
    }

    private func acquired(_ attempt: InstanceLock.Attempt) -> InstanceLock? {
        if case .acquired(let lock) = attempt { return lock }
        return nil
    }

    private func isBusy(_ attempt: InstanceLock.Attempt) -> Bool {
        if case .busy = attempt { return true }
        return false
    }

    // MARK: Where it is

    @Test("the lock file is in the folder of the app in Application Support")
    func whereTheFileIs() {
        let support = URL(fileURLWithPath: "/Users/someone/Library/Application Support")

        let file = InstanceLock.file(
            inApplicationSupport: support, bundleIdentifier: "io.github.hanaasagi.snapflare")

        let folder = "/Users/someone/Library/Application Support/io.github.hanaasagi.snapflare"
        #expect(file.path == folder + "/instance.lock")
    }

    @Test("the lock file of the running app is in Application Support, which is not cleaned up")
    func liveFileIsInApplicationSupport() {
        let support = URL.applicationSupportDirectory.path

        let live = InstanceLock.liveFile

        #expect(live.path.hasPrefix(support + "/"))
        #expect(live.lastPathComponent == InstanceLock.fileName)
    }

    @Test("it is the folder the recent screenshots are in, which the system names after the app")
    func sameFolderAsTheRecents() {
        let support = URL(fileURLWithPath: "/support")
        let lock = InstanceLock.file(inApplicationSupport: support, bundleIdentifier: "a.b.c")
        let recents = RecentStore.root(inApplicationSupport: support, bundleIdentifier: "a.b.c")

        #expect(lock.deletingLastPathComponent() == recents.deletingLastPathComponent())
    }

    // MARK: Taking it

    @Test("the first try takes the lock, and makes the folder and the file it needs")
    func firstTry() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)

        let lock = acquired(InstanceLock.attempt(at: file))

        #expect(lock != nil)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test("a second try, while the first holds the lock, finds it taken")
    func secondTryIsBusy() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)

        let first = acquired(InstanceLock.attempt(at: file))
        let second = InstanceLock.attempt(at: file)

        #expect(first != nil)
        #expect(isBusy(second))
        withExtendedLifetime(first) {}
    }

    @Test("when the holder lets go, the next try takes the lock")
    func letGo() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)

        var first = acquired(InstanceLock.attempt(at: file))
        #expect(isBusy(InstanceLock.attempt(at: file)))
        first = nil

        #expect(waitForTheLock(at: file) != nil)
        _ = first
    }

    @Test("the file is never deleted: a new file would let another copy start beside the old one")
    func fileStays() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)

        var lock = acquired(InstanceLock.attempt(at: file))
        lock = nil

        #expect(FileManager.default.fileExists(atPath: file.path))
        _ = lock
    }

    @Test("a lock file that cannot be opened is a failure, not a lock that is taken")
    func failure() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        // The folder of the app is a file, so nothing can be made inside it.
        let blocker = folder.url.appendingPathComponent(Self.bundleIdentifier)
        try Data().write(to: blocker)

        let attempt = InstanceLock.attempt(at: file(in: folder))

        guard case .failed(let code) = attempt else {
            Issue.record("expected a failure, got \(attempt)")
            return
        }
        #expect(code == ENOTDIR)
    }

    @Test("a refusal that says another file holds the lock is busy, and any other refusal is not")
    func refusals() {
        guard case .busy = InstanceLock.attempt(refusedBecause: EWOULDBLOCK) else {
            Issue.record("a lock that is held was not taken to be busy")
            return
        }
        // A file system that cannot lock is no other copy.
        for reason in [ENOLCK, EOPNOTSUPP, EINVAL, EBADF] {
            guard case .failed(let code) = InstanceLock.attempt(refusedBecause: reason) else {
                Issue.record("the refusal \(reason) was not taken to be a failure")
                continue
            }
            #expect(code == reason)
        }
    }

    // MARK: Other processes

    /// A process that takes the lock on `file`, says so, and then waits. Nil when it could not.
    private func holder(of file: URL) throws -> Process? {
        let script = """
            use Fcntl qw(:flock);
            open(my $handle, '>>', $ARGV[0]) or exit 2;
            flock($handle, LOCK_EX | LOCK_NB) or exit 3;
            $| = 1;
            print "locked\\n";
            sleep 60;
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", script, file.path]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        // The watchdog: a holder that is still there after a while is taken away.
        DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
            if process.isRunning { process.terminate() }
        }
        let said = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
        guard said.contains("locked") else {
            if process.isRunning { process.terminate() }
            return nil
        }
        return process
    }

    /// Takes the lock as soon as it can be taken, for at most two seconds. A lock that was let go
    /// is not always free that very moment: a process that another test starts just then holds a
    /// copy of the descriptor until it has begun to run, and the lock stays until it does.
    private func waitForTheLock(at file: URL) -> InstanceLock? {
        for _ in 0..<40 {
            if let lock = acquired(InstanceLock.attempt(at: file)) { return lock }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return nil
    }

    @Test("another process that holds the lock makes a try busy, and a killed one lets go of it")
    func anotherProcess() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

        let process = try #require(try holder(of: file), "the other process did not get the lock")
        defer { if process.isRunning { process.terminate() } }
        #expect(isBusy(InstanceLock.attempt(at: file)))

        // The case that matters for a crash: no quit, no clean-up, the process just ends.
        kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()

        #expect(waitForTheLock(at: file) != nil)
    }

    @Test("a process this one starts does not keep the lock when this one lets go of it")
    func childDoesNotInheritTheLock() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = file(in: folder)

        var lock = acquired(InstanceLock.attempt(at: file))
        #expect(lock != nil)

        // A plain spawn, which hands on every descriptor that is not marked close-on-exec.
        var child: pid_t = 0
        var arguments: [UnsafeMutablePointer<CChar>?] = [strdup("sleep"), strdup("30"), nil]
        var environment: [UnsafeMutablePointer<CChar>?] = [nil]
        defer { for argument in arguments { free(argument) } }
        let status = posix_spawn(&child, "/bin/sleep", nil, nil, &arguments, &environment)
        try #require(status == 0, "could not start the child process")
        defer {
            kill(child, SIGKILL)
            var exitStatus: Int32 = 0
            waitpid(child, &exitStatus, 0)
        }

        lock = nil

        #expect(waitForTheLock(at: file) != nil)
        _ = lock
    }
}
