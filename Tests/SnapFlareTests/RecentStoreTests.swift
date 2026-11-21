import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

private enum Damage: String, CaseIterable, CustomTestStringConvertible {
    case emptyFolder = "the folder is empty"
    case noMeta = "meta.json is missing"
    case brokenMeta = "meta.json is not JSON"
    case metaOfTheWrongShape = "meta.json lacks the fields"
    case noOriginal = "original.png is missing"
    case noThumbnail = "thumbnail.png is missing"
    case brokenThumbnail = "thumbnail.png is not an image"

    var testDescription: String { rawValue }

    func apply(to directory: URL) throws {
        let manager = FileManager.default
        func remove(_ name: String) throws {
            try manager.removeItem(at: directory.appendingPathComponent(name))
        }
        func overwrite(_ name: String, with text: String) throws {
            try Data(text.utf8).write(to: directory.appendingPathComponent(name))
        }
        switch self {
        case .emptyFolder:
            for name in ["meta.json", "original.png", "thumbnail.png"] { try remove(name) }
        case .noMeta: try remove("meta.json")
        case .brokenMeta: try overwrite("meta.json", with: "{ not json")
        case .metaOfTheWrongShape: try overwrite("meta.json", with: #"{"pixelWidth":"wide"}"#)
        case .noOriginal: try remove("original.png")
        case .noThumbnail: try remove("thumbnail.png")
        case .brokenThumbnail: try overwrite("thumbnail.png", with: "not an image")
        }
    }
}

@Suite("RecentStore")
struct RecentStoreTests {
    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func directory(of id: String, in store: RecentStore) -> URL {
        store.root.appendingPathComponent(id, isDirectory: true)
    }

    // MARK: - Writing and reading

    @Test("a record is a folder with the original, the thumbnail and the metadata")
    func addWritesTheThreeFiles() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        let record = RecentFixtures.record(id)

        try await store.add(record)

        let directory = directory(of: id, in: store)
        #expect(names(in: store.root) == [id])
        #expect(names(in: directory) == ["meta.json", "original.png", "thumbnail.png"])
        #expect(
            try Data(contentsOf: directory.appendingPathComponent("original.png"))
                == record.original)
        #expect(
            try Data(contentsOf: directory.appendingPathComponent("thumbnail.png"))
                == record.thumbnail)
    }

    @Test("the metadata reads back as it was written")
    func metaReadsBack() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()

        try await store.add(RecentFixtures.record(id, width: 3024, height: 1964, scale: 2))

        let data = try Data(
            contentsOf: directory(of: id, in: store).appendingPathComponent("meta.json"))
        let meta = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(meta["pixelWidth"] as? Int == 3024)
        #expect(meta["pixelHeight"] as? Int == 1964)
        #expect(meta["scale"] as? Double == 2)
        let capturedAt = try #require(meta["capturedAt"] as? Double)
        #expect(abs(capturedAt - RecentFixtures.moment.timeIntervalSince1970) < 0.001)
        #expect(meta["version"] == nil)
    }

    @Test("the folder for the records is created when it does not exist yet")
    func addCreatesTheRootFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let root = folder.url.appendingPathComponent("a/b/Recents", isDirectory: true)
        let store = RecentStore(root: root)

        try await store.add(RecentFixtures.record(RecentFixtures.id()))

        #expect(names(in: root).count == 1)
    }

    @Test("a store with nothing on disk lists nothing")
    func emptyStoreLoadsNothing() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        #expect(await RecentStore.test(in: folder).load().isEmpty)
    }

    @Test("records are listed newest first, whatever the order they were written in")
    func loadListsNewestFirst() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = [10, 30, 20].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }

        let items = await store.load()

        #expect(items.map(\.id) == [ids[1], ids[2], ids[0]])
    }

    @Test("a listed record has its size, scale, capture time and a decoded thumbnail")
    func loadedRecordCarriesItsDetails() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id(secondsAfter: 5)
        try await store.add(RecentFixtures.record(id, width: 2560, height: 1440, scale: 1))

        let item = try #require(await store.load().first)
        let details = try #require(item.details)

        #expect(item.id == id)
        #expect(!item.isDamaged)
        #expect(abs(item.capturedAt.timeIntervalSince(RecentFixtures.moment + 5)) < 0.001)
        #expect(details.pixelWidth == 2560)
        #expect(details.pixelHeight == 1440)
        #expect(details.scale == 1)
        #expect(details.thumbnail.width == 120)
        #expect(details.thumbnail.height == 76)
    }

    @Test("a new store on the same folder lists the same records in the same order")
    func recordsSurviveARestart() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let first = RecentStore.test(in: folder)
        let ids = [1, 2, 3].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await first.add(RecentFixtures.record(id)) }

        let items = await RecentStore.test(in: folder).load()

        #expect(items.map(\.id) == ids.reversed())
        #expect(items.allSatisfy { !$0.isDamaged })
    }

    // MARK: - The limit

    @Test("the product keeps five records")
    func limitIsFive() {
        #expect(RecentStore.limit == 5)
    }

    @Test("the sixth record pushes out the oldest one and deletes its folder")
    func sixthRecordEvictsTheOldest() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = (1...6).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids.dropLast() {
            #expect(try await store.add(RecentFixtures.record(id)).isEmpty)
        }

        let evicted = try await store.add(RecentFixtures.record(ids[5]))

        #expect(evicted == [ids[0]])
        #expect(names(in: store.root) == Array(ids.dropFirst()))
        #expect(await store.load().map(\.id) == ids.dropFirst().reversed())
    }

    @Test("a record older than the five that are kept is pushed out at once")
    func olderRecordIsEvictedAtOnce() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let kept = (10...14).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in kept { try await store.add(RecentFixtures.record(id)) }
        let late = RecentFixtures.id(secondsAfter: 1)

        let evicted = try await store.add(RecentFixtures.record(late))

        #expect(evicted == [late])
        #expect(names(in: store.root) == kept)
    }

    @Test("loading deletes the records beyond the limit, oldest first")
    func loadEvictsTheExtraRecords() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let wide = RecentStore.test(in: folder, limit: 8)
        let ids = (1...7).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await wide.add(RecentFixtures.record(id)) }

        let items = await RecentStore.test(in: folder).load()

        #expect(items.map(\.id) == ids.dropFirst(2).reversed())
        #expect(names(in: wide.root) == Array(ids.dropFirst(2)))
    }

    @Test("pushing a record out never touches the screenshot file it points to")
    func evictionLeavesTheScreenshotFile() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = (1...6).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        let screenshot = folder.url.appendingPathComponent("Screenshot 1.png")
        try Data("a screenshot".utf8).write(to: screenshot)
        try await store.add(RecentFixtures.record(ids[0]))
        try await store.recordSavedFile(screenshot, for: ids[0])
        for id in ids.dropFirst() { try await store.add(RecentFixtures.record(id)) }

        #expect(!names(in: store.root).contains(ids[0]))
        #expect(try Data(contentsOf: screenshot) == Data("a screenshot".utf8))
    }

    // MARK: - Records that cannot be read

    @Test(
        "a damaged record is listed as damaged and the others are not affected",
        arguments: Damage.allCases)
    fileprivate func damagedRecordIsListedAsDamaged(_ damage: Damage) async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = [1, 2, 3].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }
        try damage.apply(to: directory(of: ids[1], in: store))

        let items = await store.load()

        #expect(items.map(\.id) == ids.reversed())
        #expect(items.map(\.isDamaged) == [false, true, false])
        let damaged = items[1]
        #expect(damaged.details == nil)
        #expect(abs(damaged.capturedAt.timeIntervalSince(RecentFixtures.moment + 2)) < 0.001)
        #expect(items[0].details?.pixelWidth == 3024)
        #expect(items[2].details?.pixelWidth == 3024)
    }

    @Test("a damaged record counts against the limit like any other")
    func damagedRecordTakesAPlace() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = (1...6).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids.dropLast() { try await store.add(RecentFixtures.record(id)) }
        try Damage.noMeta.apply(to: directory(of: ids[2], in: store))

        let evicted = try await store.add(RecentFixtures.record(ids[5]))

        #expect(evicted == [ids[0]])
        #expect(await store.load().filter(\.isDamaged).count == 1)
    }

    @Test("things in the folder whose names are not those of a record are left alone")
    func foreignEntriesAreIgnored() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = (1...5).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }
        let manager = FileManager.default
        try Data("x".utf8).write(to: store.root.appendingPathComponent(".DS_Store"))
        try manager.createDirectory(
            at: store.root.appendingPathComponent("notes"), withIntermediateDirectories: true)
        try manager.createDirectory(
            at: store.root.appendingPathComponent("20261121T093105042-9F3A7C1E"),
            withIntermediateDirectories: true)
        // A file, not a folder, with the name of a record.
        try Data("x".utf8).write(
            to: store.root.appendingPathComponent("20250101T000000000-00000000"))

        let items = await store.load()
        try await store.add(RecentFixtures.record(RecentFixtures.id(secondsAfter: 6)))

        #expect(items.map(\.id) == ids.reversed())
        #expect(
            names(in: store.root).filter { !ids.contains($0) }.sorted()
                == [
                    ".DS_Store", "20250101T000000000-00000000", "20261121T093105042-9F3A7C1E",
                    RecentFixtures.id(secondsAfter: 6), "notes",
                ].sorted())
    }

    // MARK: - Failures

    @Test("when the folder cannot be written the error is thrown and nothing is left behind")
    func failedWriteLeavesNothing() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: folder.url.path)
        let store = RecentStore.test(in: folder)

        await #expect(throws: (any Error).self) {
            try await store.add(RecentFixtures.record(RecentFixtures.id()))
        }

        #expect(names(in: store.root).isEmpty)
    }

    @Test("a record that fails halfway is taken back completely")
    func failedWriteIsCleanedUp() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        // A folder where meta.json goes, which is written last: the first two files are written
        // and the third cannot be.
        try FileManager.default.createDirectory(
            at: directory(of: id, in: store).appendingPathComponent("meta.json"),
            withIntermediateDirectories: true)

        await #expect(throws: (any Error).self) {
            try await store.add(RecentFixtures.record(id))
        }

        #expect(names(in: store.root).isEmpty)
    }

    @Test("when taking a failed record back fails too, what is left is a damaged record")
    func failedCleanupLeavesADamagedRecord() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        struct StuckError: Error {}
        let store = RecentStore.test(in: folder, removeItem: { _ in throw StuckError() })
        let id = RecentFixtures.id()
        try FileManager.default.createDirectory(
            at: directory(of: id, in: store).appendingPathComponent("meta.json"),
            withIntermediateDirectories: true)

        // The error of the write is the one that is thrown, not the one of the cleanup.
        await #expect(throws: (any Error).self) {
            try await store.add(RecentFixtures.record(id))
        }

        let items = await store.load()
        #expect(items.map(\.id) == [id])
        #expect(items.first?.isDamaged == true)
    }

    // MARK: - Deleting

    @Test("removing a record deletes its folder")
    func removeDeletesTheFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = [1, 2].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }

        let saved = try await store.remove(ids[0])

        #expect(saved == nil)
        #expect(names(in: store.root) == [ids[1]])
    }

    @Test("removing a record hands back where its screenshot file was saved")
    func removeReturnsTheSavedFile() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        let screenshot = folder.url.appendingPathComponent("Screenshot 2026-11-21 at 09.31.05.png")
        try await store.add(RecentFixtures.record(id))
        try await store.recordSavedFile(screenshot, for: id)

        let saved = try await store.remove(id)

        #expect(saved?.path == screenshot.path)
        #expect(names(in: store.root).isEmpty)
    }

    @Test("a record that is already gone can be removed again without an error")
    func removingTwiceIsFine() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))

        _ = try await store.remove(id)

        #expect(try await store.remove(id) == nil)
    }

    @Test("when the folder cannot be deleted the error is thrown and the record stays")
    func failedRemoveKeepsTheRecord() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        struct StuckError: Error {}
        let store = RecentStore.test(in: folder, removeItem: { _ in throw StuckError() })
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))

        await #expect(throws: StuckError.self) { _ = try await store.remove(id) }

        #expect(await store.load().map(\.id) == [id])
    }

    @Test("a record whose saved-file note cannot be read is still removed")
    func unreadableSavedFileNoteDoesNotBlockRemoval() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))
        try Data("not json".utf8).write(
            to: directory(of: id, in: store).appendingPathComponent("saved-file.json"))

        #expect(try await store.remove(id) == nil)
        #expect(names(in: store.root).isEmpty)
    }

    // MARK: - Screenshot file notes

    @Test("the path of the screenshot file is added to the record")
    func recordSavedFileWritesTheNote() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        let screenshot = folder.url.appendingPathComponent("Screenshot.png")
        try await store.add(RecentFixtures.record(id))

        try await store.recordSavedFile(screenshot, for: id)

        let note = directory(of: id, in: store).appendingPathComponent("saved-file.json")
        let json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: note)) as? [String: Any])
        #expect(json["path"] as? String == screenshot.path)
        // The note does not make a readable record unreadable.
        #expect(await store.load().first?.isDamaged == false)
    }

    @Test("a note for a record that does not exist is an error and creates nothing")
    func recordSavedFileForAMissingRecordFails() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)

        await #expect(throws: (any Error).self) {
            try await store.recordSavedFile(
                folder.url.appendingPathComponent("a.png"), for: RecentFixtures.id())
        }

        #expect(names(in: store.root).isEmpty)
    }

    // MARK: - Staying inside the folder

    @Test("nothing outside the folder of the records is created, changed or deleted")
    func storeStaysInsideItsFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let manager = FileManager.default
        let app = folder.url.appendingPathComponent("app", isDirectory: true)
        try manager.createDirectory(at: app, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: folder.url.appendingPathComponent("keep.txt"))
        try Data("keep".utf8).write(to: app.appendingPathComponent("settings.json"))
        let store = RecentStore(
            root: app.appendingPathComponent("Recents", isDirectory: true), limit: 3)
        let ids = (1...5).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }

        for id in ids { try await store.add(RecentFixtures.record(id)) }
        try await store.recordSavedFile(folder.url.appendingPathComponent("a.png"), for: ids[4])
        _ = try await store.remove(ids[3])
        _ = await store.load()

        #expect(names(in: folder.url) == ["app", "keep.txt"])
        #expect(names(in: app) == ["Recents", "settings.json"])
        #expect(names(in: store.root) == [ids[2], ids[4]])
        #expect(
            try String(contentsOf: app.appendingPathComponent("settings.json"), encoding: .utf8)
                == "keep")
    }

    @Test(
        "a name that is not the name of a record is refused before anything is deleted",
        arguments: ["..", ".", "", "../app", "a/b", "20261121T093105042-9F3A7C1E"])
    func foreignNamesAreRefused(_ name: String) async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        try await store.add(RecentFixtures.record(RecentFixtures.id()))

        await #expect(throws: RecentStore.Failure.invalidID(name)) {
            _ = try await store.remove(name)
        }
        await #expect(throws: RecentStore.Failure.invalidID(name)) {
            try await store.recordSavedFile(folder.url.appendingPathComponent("a.png"), for: name)
        }
        await #expect(throws: RecentStore.Failure.invalidID(name)) {
            try await store.add(RecentFixtures.record(name))
        }

        #expect(names(in: folder.url) == ["Recents"])
        #expect(names(in: store.root).count == 1)
    }

    @Test("the records of the app live in Recents, in the folder the system names for the app")
    func rootIsInApplicationSupport() throws {
        let support = URL(fileURLWithPath: "/Users/someone/Library/Application Support")

        let root = RecentStore.root(
            inApplicationSupport: support, bundleIdentifier: "com.example.app")

        #expect(root.path == "/Users/someone/Library/Application Support/com.example.app/Recents")
        // The store the app really uses is in the Application Support folder the system names,
        // in a folder of its own. Asking for its root touches nothing on disk.
        let system = try #require(
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
        let live = RecentStore.live.root
        #expect(live.lastPathComponent == "Recents")
        #expect(
            live.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL
                == system.standardizedFileURL)
    }

    @Test("the original of a record is a file named original.png in the folder of the record")
    func originalURL() {
        let store = RecentStore(root: URL(fileURLWithPath: "/tmp/records"))
        #expect(
            store.originalURL(for: "20261121T093105042-9f3a7c1e").path
                == "/tmp/records/20261121T093105042-9f3a7c1e/original.png")
    }
}
