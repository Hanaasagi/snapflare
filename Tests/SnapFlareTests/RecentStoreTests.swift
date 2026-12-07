import CoreGraphics
import Foundation
import Testing
import os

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
    private let day: TimeInterval = 24 * 60 * 60
    private let week = RecentRetention.standard.maxAge

    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func directory(of id: String, in store: RecentStore) -> URL {
        store.root.appendingPathComponent(id, isDirectory: true)
    }

    /// The names of `count` records taken a second apart, the first one second after the moment.
    private func makeIDs(_ count: Int) -> [String] {
        (1...count).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
    }

    /// The time at which the record that was taken `seconds` after the moment is a week old.
    private func weekOld(_ seconds: TimeInterval) -> Date {
        RecentFixtures.moment + seconds + week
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
        let store = RecentStore.test(root: root)

        try await store.add(RecentFixtures.record(RecentFixtures.id()))

        #expect(names(in: root).count == 1)
    }

    @Test("a store with nothing on disk lists nothing")
    func emptyStoreLoadsNothing() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        let loaded = await RecentStore.test(in: folder).load(decodingNewest: 5)

        #expect(loaded.records.isEmpty)
        #expect(loaded.pictures.isEmpty)
    }

    @Test("records are listed newest first, whatever the order they were written in")
    func loadListsNewestFirst() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = [10, 30, 20].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }

        let records = await store.load().records

        #expect(records.map(\.id) == [ids[1], ids[2], ids[0]])
    }

    @Test("a listed record has its size, scale and capture time, and no picture")
    func loadedRecordCarriesItsDetails() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id(secondsAfter: 5)
        try await store.add(RecentFixtures.record(id, width: 2560, height: 1440, scale: 1))

        let loaded = await store.load()
        let record = try #require(loaded.records.first)

        #expect(record.id == id)
        #expect(!record.isDamaged)
        #expect(abs(record.capturedAt.timeIntervalSince(RecentFixtures.moment + 5)) < 0.001)
        #expect(
            record.details == RecentRecord.Details(pixelWidth: 2560, pixelHeight: 1440, scale: 1))
        #expect(loaded.pictures.isEmpty)
    }

    @Test("only the newest records that were asked for come with a decoded thumbnail")
    func loadDecodesTheNewestOnly() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = makeIDs(4)
        for id in ids { try await store.add(RecentFixtures.record(id)) }

        let loaded = await store.load(decodingNewest: 2)

        #expect(loaded.records.map(\.id) == ids.reversed())
        #expect(loaded.pictures.keys.sorted() == [ids[2], ids[3]])
        let picture = try #require(loaded.pictures[ids[3]])
        #expect(picture.width == 120)
        #expect(picture.height == 76)
    }

    @Test("a new store on the same folder lists the same records in the same order")
    func recordsSurviveARestart() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let first = RecentStore.test(in: folder)
        let ids = makeIDs(3)
        for id in ids { try await first.add(RecentFixtures.record(id)) }

        let records = await RecentStore.test(in: folder).load().records

        #expect(records.map(\.id) == ids.reversed())
        #expect(records.allSatisfy { !$0.isDamaged })
    }

    // MARK: - How many are kept

    @Test("the popover shows the newest five")
    func listLimitIsFive() {
        #expect(RecentStore.limit == 5)
    }

    @Test("records beyond the five of the popover are kept")
    func recordsBeyondTheListLimitAreKept() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = makeIDs(8)
        for id in ids {
            #expect(try await store.add(RecentFixtures.record(id)).isEmpty)
        }

        #expect(names(in: store.root) == ids)
        #expect(await store.load().records.map(\.id) == ids.reversed())
    }

    // MARK: - Age

    @Test("a record that is already a week old when it is added is deleted at once")
    func addDeletesAnExpiredRecordAtOnce() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let kept = makeIDs(3)
        for id in kept { try await store.add(RecentFixtures.record(id)) }
        let old = RecentFixtures.id(secondsAfter: -8 * day)

        let evicted = try await store.add(RecentFixtures.record(old))

        #expect(evicted == [old])
        #expect(names(in: store.root) == kept)
    }

    @Test("a write deletes the records that have become a week old while the app was running")
    func addDeletesTheRecordsThatExpired() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let clock = TestClock()
        let store = RecentStore.test(in: folder, now: { clock.now })
        let ids = makeIDs(2)
        for id in ids { try await store.add(RecentFixtures.record(id)) }

        // The first record is exactly a week old, the second a second younger.
        clock.move(to: weekOld(1))
        let newest = RecentFixtures.id(secondsAfter: week)
        let evicted = try await store.add(RecentFixtures.record(newest))

        #expect(evicted == [ids[0]])
        #expect(names(in: store.root) == [ids[1], newest])
    }

    @Test("loading deletes the records that are a week old, and lists the others")
    func loadDeletesTheExpiredRecords() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(5)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id)) }

        // The second record is exactly a week old by now, the third is not.
        let later = RecentStore.test(in: folder, now: { weekOld(2) })
        let records = await later.load().records

        #expect(records.map(\.id) == ids.dropFirst(2).reversed())
        #expect(names(in: later.root) == Array(ids.dropFirst(2)))
    }

    @Test("pruning deletes the expired records and says which, oldest first")
    func pruneReportsWhatItDeleted() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(4)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id)) }
        let later = RecentStore.test(in: folder, now: { weekOld(3) })

        #expect(await later.prune() == [ids[0], ids[1], ids[2]])
        #expect(names(in: later.root) == [ids[3]])
        // Nothing is left to delete the second time.
        #expect(await later.prune().isEmpty)
    }

    @Test("a clock that was set back loses nothing: records taken after now are kept")
    func clockSetBackKeepsEveryRecord() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(3)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id)) }

        let earlier = RecentStore.test(in: folder, now: { RecentFixtures.moment - 30 * day })

        #expect(await earlier.prune().isEmpty)
        #expect(await earlier.load().records.map(\.id) == ids.reversed())
    }

    @Test("a record that is damaged is deleted when it expires, like any other")
    func damagedRecordExpiresLikeAnyOther() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(3)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id)) }
        try Damage.noMeta.apply(to: directory(of: ids[0], in: writer))

        let later = RecentStore.test(in: folder, now: { weekOld(2) })

        #expect(await later.prune() == [ids[0], ids[1]])
        #expect(names(in: later.root) == [ids[2]])
    }

    @Test("expiring a record never touches the screenshot file it points to")
    func expiryLeavesTheScreenshotFile() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let writer = RecentStore.test(in: folder)
        let ids = makeIDs(2)
        let screenshot = folder.url.appendingPathComponent("Screenshot 1.png")
        try Data("a screenshot".utf8).write(to: screenshot)
        try await writer.add(RecentFixtures.record(ids[0]))
        try await writer.recordSavedFile(screenshot, for: ids[0])
        try await writer.add(RecentFixtures.record(ids[1]))

        let later = RecentStore.test(in: folder, now: { weekOld(1) })

        #expect(await later.prune() == [ids[0]])
        #expect(!names(in: later.root).contains(ids[0]))
        #expect(try Data(contentsOf: screenshot) == Data("a screenshot".utf8))
    }

    @Test("a record whose folder cannot be deleted is not listed, not reported, and tried again")
    func stuckRecordIsRetried() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        struct StuckError: Error {}
        let stuck = OSAllocatedUnfairLock(initialState: true)
        let ids = makeIDs(2)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id)) }
        let later = RecentStore.test(
            in: folder, now: { weekOld(1) },
            removeItem: {
                if stuck.withLock({ $0 }) { throw StuckError() }
                try FileManager.default.removeItem(at: $0)
            })

        #expect(await later.load().records.map(\.id) == [ids[1]])
        #expect(await later.prune().isEmpty)
        #expect(names(in: later.root) == ids)

        stuck.withLock { $0 = false }
        #expect(await later.prune() == [ids[0]])
        #expect(names(in: later.root) == [ids[1]])
    }

    @Test("the days are asked for each time the rules apply, so a change acts on the next prune")
    func retentionFollowsTheProvider() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let days = OSAllocatedUnfairLock(initialState: 7)
        let clock = RecentFixtures.moment + 5 * day + 60
        let store = RecentStore(
            root: folder.url.appendingPathComponent("Recents", isDirectory: true),
            retention: { RecentRetention.keeping(days: days.withLock { $0 }) },
            now: { clock })
        // Taken five days, three days and one day before the clock, and a minute.
        let ids = [0, 2, 4].map { RecentFixtures.id(secondsAfter: TimeInterval($0) * day) }
        for id in ids { try await store.add(RecentFixtures.record(id)) }
        #expect(names(in: store.root) == ids)
        #expect(store.currentRetention == .keeping(days: 7))

        // The days are made fewer, step by step: what is older than them goes, and no sooner.
        days.withLock { $0 = 4 }
        #expect(store.currentRetention == .keeping(days: 4))
        #expect(await store.prune() == [ids[0]])
        days.withLock { $0 = 2 }
        #expect(await store.prune() == [ids[1]])

        // More days bring nothing back and delete nothing.
        days.withLock { $0 = 30 }
        #expect(await store.prune().isEmpty)
        #expect(names(in: store.root) == [ids[2]])

        days.withLock { $0 = 1 }
        #expect(await store.prune() == [ids[2]])
        #expect(names(in: store.root).isEmpty)
    }

    @Test("a write and a load apply the days that are in effect then, not the ones at the start")
    func writeAndLoadUseTheCurrentDays() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let days = OSAllocatedUnfairLock(initialState: 30)
        let clock = RecentFixtures.moment + 10 * day
        let store = RecentStore(
            root: folder.url.appendingPathComponent("Recents", isDirectory: true),
            retention: { RecentRetention.keeping(days: days.withLock { $0 }) },
            now: { clock })
        let tenDaysOld = RecentFixtures.id(secondsAfter: 0)
        let fiveDaysOld = RecentFixtures.id(secondsAfter: 5 * day)
        try await store.add(RecentFixtures.record(tenDaysOld))
        #expect(names(in: store.root) == [tenDaysOld])

        // With fewer days a write deletes the record that is older than them, as it is added.
        days.withLock { $0 = 7 }
        let evicted = try await store.add(RecentFixtures.record(fiveDaysOld))
        #expect(evicted == [tenDaysOld])

        days.withLock { $0 = 3 }
        #expect(await store.load().records.isEmpty)
        #expect(names(in: store.root).isEmpty)
    }

    @Test("the store of the app keeps for the days saved in Settings, and a week when none are")
    func savedRetentionFollowsTheSetting() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let key = AppPreferences.recentRetentionDaysKey

        #expect(RecentStore.savedRetention(in: temporary.defaults) == .standard)
        temporary.defaults.set(30, forKey: key)
        #expect(RecentStore.savedRetention(in: temporary.defaults) == .keeping(days: 30))
        // A value that cannot be used is a week, not the nearest day that can.
        temporary.defaults.set(0, forKey: key)
        #expect(RecentStore.savedRetention(in: temporary.defaults) == .standard)
        // The setting is read when the rules apply: a change is seen at once.
        AppPreferences(defaults: temporary.defaults).setRecentRetentionDays(90)
        #expect(RecentStore.savedRetention(in: temporary.defaults) == .keeping(days: 90))
    }

    // MARK: - Size

    @Test("when the records take too much room the oldest are deleted, and the newest stay")
    func pruneDeletesTheOldestOverTheSizeLimit() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(3)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id, originalBytes: 1_000)) }
        let size = RecentFixtures.bytes(in: directory(of: ids[0], in: writer))

        // Room for two records and a half: the third takes the room of the first.
        let capped = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: 2 * size + size / 2))

        #expect(await capped.prune() == [ids[0]])
        #expect(names(in: capped.root) == [ids[1], ids[2]])
    }

    @Test("a write that makes the records too big deletes the oldest ones at once")
    func addDeletesTheOldestOverTheSizeLimit() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(3)
        let measure = RecentStore.test(in: folder)
        try await measure.add(RecentFixtures.record(ids[0], originalBytes: 1_000))
        let size = RecentFixtures.bytes(in: directory(of: ids[0], in: measure))
        let store = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: 2 * size + size / 2))

        #expect(try await store.add(RecentFixtures.record(ids[1], originalBytes: 1_000)).isEmpty)
        let evicted = try await store.add(RecentFixtures.record(ids[2], originalBytes: 1_000))

        #expect(evicted == [ids[0]])
        #expect(names(in: store.root) == [ids[1], ids[2]])
    }

    @Test("what a record takes is every file in its folder, not only the three it was written with")
    func sizeCountsEveryFileOfARecord() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(2)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id, originalBytes: 1_000)) }
        let size = RecentFixtures.bytes(in: directory(of: ids[1], in: writer))
        try Data(count: 5_000).write(
            to: directory(of: ids[0], in: writer).appendingPathComponent("saved-file.json"))

        // Room for two ordinary records: the extra bytes of the older one are what is too much.
        let capped = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: 2 * size + 100))

        #expect(await capped.prune() == [ids[0]])
    }

    @Test("the size limit is a number of bytes the records may take together, not one record")
    func sizeLimitIsForAllRecordsTogether() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(3)
        let writer = RecentStore.test(in: folder)
        for id in ids { try await writer.add(RecentFixtures.record(id, originalBytes: 1_000)) }
        let total = ids.reduce(Int64(0)) {
            $0 + RecentFixtures.bytes(in: directory(of: $1, in: writer))
        }

        let exactly = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: total))
        let oneByteLess = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: total - 1))

        #expect(await exactly.prune().isEmpty)
        #expect(await oneByteLess.prune() == [ids[0]])
    }

    // MARK: - Pushing a record out leaves the user's file

    @Test("deleting a record for its size never touches the screenshot file it points to")
    func sizeLimitLeavesTheScreenshotFile() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let ids = makeIDs(2)
        let writer = RecentStore.test(in: folder)
        let screenshot = folder.url.appendingPathComponent("Screenshot 1.png")
        try Data("a screenshot".utf8).write(to: screenshot)
        try await writer.add(RecentFixtures.record(ids[0], originalBytes: 1_000))
        try await writer.recordSavedFile(screenshot, for: ids[0])
        try await writer.add(RecentFixtures.record(ids[1], originalBytes: 1_000))
        let size = RecentFixtures.bytes(in: directory(of: ids[1], in: writer))
        let capped = RecentStore.test(
            in: folder, retention: RecentRetention(maxAge: week, maxBytes: size + size / 2))

        #expect(await capped.prune() == [ids[0]])
        #expect(try Data(contentsOf: screenshot) == Data("a screenshot".utf8))
    }

    // MARK: - Records that cannot be read

    @Test(
        "a damaged record is listed as damaged and the others are not affected",
        arguments: Damage.allCases, [0, 3])
    fileprivate func damagedRecordIsListedAsDamaged(_ damage: Damage, decoding count: Int)
        async throws
    {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = makeIDs(3)
        for id in ids { try await store.add(RecentFixtures.record(id)) }
        try damage.apply(to: directory(of: ids[1], in: store))

        let loaded = await store.load(decodingNewest: count)

        let records = loaded.records
        #expect(records.map(\.id) == ids.reversed())
        #expect(records.map(\.isDamaged) == [false, true, false])
        let damaged = records[1]
        #expect(damaged.details == nil)
        #expect(abs(damaged.capturedAt.timeIntervalSince(RecentFixtures.moment + 2)) < 0.001)
        #expect(records[0].details?.pixelWidth == 3024)
        #expect(records[2].details?.pixelWidth == 3024)
        // A damaged record has no picture, and the others have one when they were to be decoded.
        #expect(loaded.pictures.keys.sorted() == (count == 0 ? [] : [ids[0], ids[2]]))
    }

    @Test("things in the folder whose names are not those of a record are left alone")
    func foreignEntriesAreIgnored() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = makeIDs(5)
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

        let records = await store.load().records
        try await store.add(RecentFixtures.record(RecentFixtures.id(secondsAfter: 6)))

        #expect(records.map(\.id) == ids.reversed())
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

        let records = await store.load().records
        #expect(records.map(\.id) == [id])
        #expect(records.first?.isDamaged == true)
    }

    // MARK: - Deleting

    @Test("removing a record deletes its folder")
    func removeDeletesTheFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let ids = makeIDs(2)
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

        #expect(await store.load().records.map(\.id) == [id])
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
        #expect(await store.load().records.first?.isDamaged == false)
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

    // MARK: - Thumbnails

    @Test("the thumbnail of a record is read and decoded when it is asked for")
    func thumbnailOfARecord() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))

        let picture = try #require(await store.thumbnail(of: id))

        #expect(picture.width == 120)
        #expect(picture.height == 76)
    }

    @Test("a thumbnail that cannot be read, a missing record, or a foreign name has no picture")
    func thumbnailOfSomethingThatIsNotThere() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))
        try Damage.brokenThumbnail.apply(to: directory(of: id, in: store))
        // A real picture where the foreign name below leads: it must not be read.
        let outside = folder.url.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try RecentFixtures.thumbnailPNG.write(to: outside.appendingPathComponent("thumbnail.png"))

        #expect(await store.thumbnail(of: id) == nil)
        #expect(await store.thumbnail(of: RecentFixtures.id(secondsAfter: 99)) == nil)
        #expect(await store.thumbnail(of: "../outside") == nil)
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
        let clock = TestClock()
        let store = RecentStore.test(
            root: app.appendingPathComponent("Recents", isDirectory: true),
            now: { clock.now })
        let ids = makeIDs(5)

        for id in ids { try await store.add(RecentFixtures.record(id)) }
        try await store.recordSavedFile(folder.url.appendingPathComponent("a.png"), for: ids[4])
        _ = try await store.remove(ids[3])
        // The first two records are a week old by now.
        clock.move(to: weekOld(2))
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

    @Test("the thumbnail of a record is a file named thumbnail.png in the folder of the record")
    func thumbnailURL() {
        let store = RecentStore(root: URL(fileURLWithPath: "/tmp/records"))
        #expect(
            store.thumbnailURL(for: "20261121T093105042-9f3a7c1e").path
                == "/tmp/records/20261121T093105042-9f3a7c1e/thumbnail.png")
    }
}
