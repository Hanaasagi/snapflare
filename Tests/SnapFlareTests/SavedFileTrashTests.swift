import Foundation
import Testing

@testable import SnapFlare

/// A list of what was passed to an injected closure, safe to fill from any thread.
final class CallLog<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Value] = []

    func append(_ value: Value) {
        lock.withLock { storage.append(value) }
    }

    var values: [Value] { lock.withLock { storage } }
}

private struct TrashRefused: Error, Equatable {}

@Suite("SavedFileTrash")
struct SavedFileTrashTests {
    /// A trash that records what it was asked to move, and moves nothing.
    private func trash(
        log: CallLog<URL>, failing: Bool = false
    ) -> SavedFileTrash {
        SavedFileTrash { url in
            log.append(url)
            if failing { throw TrashRefused() }
        }
    }

    @Test("a regular file is moved to the Trash")
    func regularFileIsTrashed() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("Screenshot.png")
        try Data("a screenshot".utf8).write(to: file)
        let log = CallLog<URL>()

        let outcome = trash(log: log).run(file)

        guard case .trashed = outcome else {
            Issue.record("expected the file to be trashed, got \(outcome)")
            return
        }
        #expect(log.values == [file])
    }

    @Test("the content of the file does not matter: one the user has edited is moved as well")
    func editedFileIsTrashedToo() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("Screenshot.png")
        // Not even an image any more: whatever is there is the user's to delete.
        try Data("something the user saved over the screenshot".utf8).write(to: file)
        let log = CallLog<URL>()

        _ = trash(log: log).run(file)

        #expect(log.values == [file])
    }

    @Test("nothing is moved when there is no file at the path")
    func missingFileIsSkipped() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let log = CallLog<URL>()

        let outcome = trash(log: log).run(folder.url.appendingPathComponent("moved away.png"))

        guard case .skipped(.missing) = outcome else {
            Issue.record("expected the file to be skipped as missing, got \(outcome)")
            return
        }
        #expect(log.values.isEmpty)
    }

    @Test("nothing is moved when the path is a folder")
    func folderIsSkipped() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let directory = folder.url.appendingPathComponent("Screenshot.png", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let log = CallLog<URL>()

        let outcome = trash(log: log).run(directory)

        guard case .skipped(.notARegularFile) = outcome else {
            Issue.record("expected the folder to be skipped, got \(outcome)")
            return
        }
        #expect(log.values.isEmpty)
        #expect(FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("nothing is moved when the path is a link, and what it points to stays")
    func symbolicLinkIsSkipped() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let target = folder.url.appendingPathComponent("target.png")
        try Data("not ours".utf8).write(to: target)
        let link = folder.url.appendingPathComponent("Screenshot.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let log = CallLog<URL>()

        let outcome = trash(log: log).run(link)

        guard case .skipped(.notARegularFile) = outcome else {
            Issue.record("expected the link to be skipped, got \(outcome)")
            return
        }
        #expect(log.values.isEmpty)
        #expect(try Data(contentsOf: target) == Data("not ours".utf8))
    }

    @Test("a Trash that refuses the file is reported with its error")
    func refusalIsReported() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("Screenshot.png")
        try Data("a screenshot".utf8).write(to: file)
        let log = CallLog<URL>()

        let outcome = trash(log: log, failing: true).run(file)

        guard case .failed(let error) = outcome else {
            Issue.record("expected a failure, got \(outcome)")
            return
        }
        #expect(error as? TrashRefused == TrashRefused())
        #expect(log.values == [file])
    }
}
