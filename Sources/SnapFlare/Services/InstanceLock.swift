import Darwin
import Foundation

/// The lock that lets one copy of the app run at a time (F-018, ADR-052): an exclusive `flock` on
/// a file in the app's own folder of Application Support.
///
/// The system lets go of the lock when the process ends, however it ends: a quit, a crash, a kill.
/// So nothing needs cleaning up after a crash and there is no stale lock file, and the file is
/// never deleted: a copy that deleted it would let the next one lock a new file while the old
/// copy still ran. The object holds the file open, and with it the lock, for as long as it lives;
/// the app keeps it for the whole life of the process.
///
/// The file also holds the number of the process that took the lock, for the notice of a copy that
/// finds it taken, which names the copy that runs (`holder(at:)`). Only the lock says who runs:
/// the number is a name for the notice, and one that is wrong or missing is not an error.
final class InstanceLock: @unchecked Sendable {
    /// What one try to take the lock came to.
    enum Attempt {
        case acquired(InstanceLock)
        /// Another open file holds the lock: another process, or this one through another
        /// descriptor.
        case busy
        /// The file could not be opened or locked, for the reason `errno` names.
        case failed(errno: Int32)
    }

    static let fileName = "instance.lock"

    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }

    /// Opens `file`, which is made when it is not there, and tries to lock it. It does not wait.
    /// The descriptor is not handed on to a process this one starts (`O_CLOEXEC`): a copy of the
    /// app that is started while this one runs must not keep the lock alive after this one quit.
    static func attempt(at file: URL) -> Attempt {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(file.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return .failed(errno: errno) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let reason = errno
            close(descriptor)
            return attempt(refusedBecause: reason)
        }
        let lock = InstanceLock(descriptor: descriptor)
        lock.writeProcessNumber()
        return .acquired(lock)
    }

    /// Writes the number of this process over whatever the file held, such as the number of an
    /// earlier holder, which may be longer. A write that fails is not a failure of the lock.
    private func writeProcessNumber() {
        _ = ftruncate(descriptor, 0)
        let line = "\(getpid())\n"
        _ = line.withCString { pwrite(descriptor, $0, strlen($0), 0) }
    }

    /// The number of the process that holds the lock on `file`, as that process wrote it when it
    /// took the lock: for the notice of a copy that found the lock taken. Nil when the file has
    /// no such number: the holder is a copy from before the numbers were written, or has not
    /// written it yet. It is nil as well when no process runs under the number, which is what a
    /// number that an earlier holder left behind comes to.
    static func holder(
        at file: URL, isRunning: (Int32) -> Bool = InstanceLock.processIsRunning
    ) -> Int32? {
        guard let text = try? String(contentsOf: file, encoding: .utf8),
            let number = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)),
            number > 0, isRunning(number)
        else { return nil }
        return number
    }

    /// Whether a process runs under `number`. A process of another user is not allowed a signal,
    /// and that says it runs.
    static func processIsRunning(_ number: Int32) -> Bool {
        kill(number, 0) == 0 || errno == EPERM
    }

    /// What it comes to when `flock` refuses with the error `reason`. `EWOULDBLOCK` says that
    /// another open file holds the lock. Any other reason is the file system saying that it cannot
    /// lock (a few network volumes cannot): that is no other copy, so it is a failure, and the
    /// start goes on (`InstanceGuard`).
    static func attempt(refusedBecause reason: Int32) -> Attempt {
        reason == EWOULDBLOCK ? .busy : .failed(errno: reason)
    }

    /// Where the lock file of the app of `bundleIdentifier` is: in its own folder of Application
    /// Support, the one the recent screenshots are in, which the system names after the bundle
    /// identifier.
    static func file(inApplicationSupport folder: URL, bundleIdentifier: String) -> URL {
        folder.appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    /// The lock file of the app that is running.
    static var liveFile: URL {
        file(
            inApplicationSupport: .applicationSupportDirectory,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.hanaasagi.snapflare")
    }
}
