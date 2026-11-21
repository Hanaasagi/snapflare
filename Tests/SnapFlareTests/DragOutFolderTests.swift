import Foundation
import Testing

@testable import SnapFlare

/// The folder behind the real file a drag out carries (ADR-013). It deletes things, so most of
/// these tests are about what it must leave alone. Every folder under test sits inside a
/// temporary folder of the test, next to files that have to survive.
@Suite("DragOutFolder")
struct DragOutFolderTests {
    /// Pretends the folder was made `seconds` ago. Creation dates can be set, so no test waits.
    private static func age(_ url: URL, by seconds: TimeInterval) throws {
        try FileManager.default.setAttributes(
            [.creationDate: Date().addingTimeInterval(-seconds)], ofItemAtPath: url.path)
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    @Test("an export is a file with the given name and exactly the given bytes")
    func exportWritesTheFile() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)
        let bytes = Data("bytes that no encoder would produce".utf8)

        let url = try folder.export(bytes, named: "截屏2026-11-21 10.19.50.png")

        #expect(url.lastPathComponent == "截屏2026-11-21 10.19.50.png")
        #expect(try Data(contentsOf: url) == bytes)
        // One folder of its own between the file and the root of the drag-out folder.
        #expect(
            url.deletingLastPathComponent().deletingLastPathComponent().resolvingSymlinksInPath()
                .path == folder.root.resolvingSymlinksInPath().path)
    }

    @Test("every export gets a folder of its own, so the same name never collides")
    func everyExportHasItsOwnFolder() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)

        let first = try folder.export(Data("first".utf8), named: "shot.png")
        let second = try folder.export(Data("second".utf8), named: "shot.png")

        #expect(first != second)
        #expect(first.lastPathComponent == second.lastPathComponent)
        #expect(try Data(contentsOf: first) == Data("first".utf8))
        #expect(try Data(contentsOf: second) == Data("second".utf8))
    }

    @Test("an export removes the folders older than the maximum age, and only those")
    func exportRemovesOldFolders() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent, maxAge: 600)
        let old = try folder.export(Data("old".utf8), named: "old.png")
        let almostOld = try folder.export(Data("almost".utf8), named: "almost.png")
        let fresh = try folder.export(Data("fresh".utf8), named: "fresh.png")
        // Half a minute either side of the limit, so a slow test machine cannot tip it over.
        try Self.age(old.deletingLastPathComponent(), by: 630)
        try Self.age(almostOld.deletingLastPathComponent(), by: 570)

        let latest = try folder.export(Data("latest".utf8), named: "latest.png")

        #expect(!Self.exists(old))
        #expect(!Self.exists(old.deletingLastPathComponent()))
        #expect(Self.exists(almostOld))
        #expect(Self.exists(fresh))
        #expect(Self.exists(latest))
    }

    @Test("removing everything empties the folder, and is fine when there is nothing to remove")
    func removeAll() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)
        let first = try folder.export(Data("first".utf8), named: "one.png")
        let second = try folder.export(Data("second".utf8), named: "two.png")

        folder.removeAll()

        #expect(!Self.exists(first))
        #expect(!Self.exists(second))
        #expect(folder.exportedFiles().isEmpty)
        // Nothing left to remove: the first launch of the app, or a second call.
        folder.removeAll()
        #expect(folder.exportedFiles().isEmpty)
    }

    @Test("cleaning never touches anything outside the folder, however old it is")
    func neverTouchesWhatIsOutside() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent, maxAge: 600)
        let neighbourFile = parent.url.appendingPathComponent("neighbour.txt")
        try Data("keep me".utf8).write(to: neighbourFile)
        let neighbourFolder = parent.url.appendingPathComponent("neighbour", isDirectory: true)
        try FileManager.default.createDirectory(
            at: neighbourFolder, withIntermediateDirectories: false)
        try Data("keep me too".utf8).write(to: neighbourFolder.appendingPathComponent("inside.txt"))
        try Self.age(neighbourFile, by: 10_000)
        try Self.age(neighbourFolder, by: 10_000)
        let old = try folder.export(Data("old".utf8), named: "old.png")
        try Self.age(old.deletingLastPathComponent(), by: 10_000)

        // The age based cleaning, then the clean sweep.
        try folder.export(Data("new".utf8), named: "new.png")
        #expect(!Self.exists(old))
        folder.removeAll()

        #expect(try Data(contentsOf: neighbourFile) == Data("keep me".utf8))
        #expect(
            try Data(contentsOf: neighbourFolder.appendingPathComponent("inside.txt"))
                == Data("keep me too".utf8))
    }

    @Test("an export that fails leaves nothing behind")
    func failedExportLeavesNothing() throws {
        struct Boom: Error {}
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)

        #expect(throws: Boom.self) {
            try folder.export(Data("bytes".utf8), named: "shot.png") { _, _ in throw Boom() }
        }
        // A write that dies halfway: the file exists when the error comes.
        #expect(throws: Boom.self) {
            try folder.export(Data("bytes".utf8), named: "shot.png") { data, url in
                try data.write(to: url)
                throw Boom()
            }
        }

        #expect(folder.exportedFiles().isEmpty)
        let leftovers =
            (try? FileManager.default.contentsOfDirectory(atPath: folder.root.path)) ?? []
        #expect(leftovers.isEmpty)
    }

    @Test("a folder that cannot be written to is an error, not a crash, and leaves nothing behind")
    func unwritableFolder() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)
        // The same folder works first, so the failure below is about its permission.
        let worked = try folder.export(Data("bytes".utf8), named: "shot.png")
        #expect(Self.exists(worked))
        // Registered after the `parent.remove()` defer, so it runs before it: a folder without
        // write permission could not be emptied.
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: folder.root.path)
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o500], ofItemAtPath: folder.root.path)

        #expect(throws: (any Error).self) {
            try folder.export(Data("bytes".utf8), named: "shot.png")
        }
        #expect(folder.exportedFiles().count == 1)
    }

    @Test("the app's own folder is a folder of its own inside the temporary directory")
    func liveFolder() {
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        let root = DragOutFolder.live.root.resolvingSymlinksInPath()

        // Removing everything deletes the root, so it must never be the temporary directory.
        #expect(root.path != temporary.path)
        #expect(root.deletingLastPathComponent().path == temporary.path)
        #expect(!root.lastPathComponent.isEmpty)
        #expect(DragOutFolder.live.maxAge == 60 * 60)
    }
}
