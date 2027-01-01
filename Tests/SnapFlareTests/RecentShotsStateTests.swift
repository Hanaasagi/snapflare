import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// What the state reported, in the order it happened.
private enum Reported: Equatable, Sendable {
    case recordFailed
    case originalUnreadable
    case clipboardFailed
    case editFailed
    case pinFailed
    case trashFailed(String)
    case dragFailed
}

private struct Refused: Error {}

/// What the state handed to Pin.
private struct Pinned: Sendable {
    let shot: Shot
    let png: EncodedPNG
    let capturedAt: Date
    let tile: CGRect
}

/// A state wired to a new temporary folder, a private pasteboard, a Trash that only writes down
/// what it was asked to move, and recorders for everything the state reports. Nothing here
/// touches the real records, clipboard or Trash.
@MainActor
private final class Harness {
    let folder: TemporaryFolder
    let store: RecentStore
    /// Not isolated, so that `deinit` can give it back.
    nonisolated(unsafe) let pasteboard: NSPasteboard
    let trashed: CallLog<URL>
    let reported: CallLog<Reported>
    /// What the editor was asked to open, in order.
    let opened: CallLog<Shot>
    /// What the state asked of the editor and of the alert, in order: "begin" when an edit
    /// starts, "open" when the editor gets the screenshot, "alert" when the failure is reported,
    /// "abandon" when the editor is told it will not open.
    let editorSteps: CallLog<String>
    /// The text of each failure to open, as the alert would show it.
    let editMessages: CallLog<String>
    /// What Pin was handed, in order.
    let pinned: CallLog<Pinned>
    /// The text of each failure to pin, as the alert would show it.
    let pinMessages: CallLog<String>
    /// The time the store counts the age of a record to. A test moves it to make records old.
    let clock: TestClock
    let state: RecentShotsState

    /// - Parameters:
    ///   - trashRefuses: The names of files the Trash refuses to take.
    ///   - removeFails: Deleting a record folder fails.
    ///   - pasteboardRefuses: The pasteboard does not take the image.
    ///   - retention: How long the store keeps records, and how much room they may take.
    ///   - tiffPixelLimit: Below this many pixels a copy offers TIFF too.
    init(
        trashRefuses: Set<String> = [], removeFails: Bool = false, pasteboardRefuses: Bool = false,
        retention: RecentRetention = .standard, tiffPixelLimit: Int = 24_000_000,
        copiedFeedback: Duration = .milliseconds(30)
    ) throws {
        let folder = try TemporaryFolder()
        let clock = TestClock()
        let store = RecentStore.test(
            in: folder, retention: retention, now: { clock.now },
            removeItem: { url in
                if removeFails { throw Refused() }
                try FileManager.default.removeItem(at: url)
            })
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
        let writer = ClipboardWriter(pasteboard: pasteboard, tiffPixelLimit: tiffPixelLimit)
        let trashed = CallLog<URL>()
        let reported = CallLog<Reported>()
        let opened = CallLog<Shot>()
        let editorSteps = CallLog<String>()
        let editMessages = CallLog<String>()
        let pinned = CallLog<Pinned>()
        let pinMessages = CallLog<String>()
        self.folder = folder
        self.store = store
        self.clock = clock
        self.pasteboard = pasteboard
        self.trashed = trashed
        self.reported = reported
        self.opened = opened
        self.editorSteps = editorSteps
        self.editMessages = editMessages
        self.pinned = pinned
        self.pinMessages = pinMessages
        state = RecentShotsState(
            store: store,
            trash: SavedFileTrash { url in
                trashed.append(url)
                if trashRefuses.contains(url.lastPathComponent) { throw Refused() }
            },
            copyToClipboard: { png, pixelCount, tiff in
                if pasteboardRefuses { throw ClipboardWriter.Failure.writeFailed }
                try writer.write(png: png, pixelCount: pixelCount, tiff: tiff)
            },
            beginOpeningEditor: { editorSteps.append("begin") },
            openEditor: {
                opened.append($0)
                editorSteps.append("open")
            },
            abandonOpeningEditor: { editorSteps.append("abandon") },
            pinShot: { shot, png, capturedAt, tile in
                pinned.append(Pinned(shot: shot, png: png, capturedAt: capturedAt, tile: tile))
            },
            reporter: RecentShotsState.Reporter(
                recordFailed: { _ in reported.append(.recordFailed) },
                originalUnreadable: { _ in reported.append(.originalUnreadable) },
                clipboardFailed: { _ in reported.append(.clipboardFailed) },
                editFailed: { error in
                    reported.append(.editFailed)
                    editorSteps.append("alert")
                    editMessages.append(error.localizedDescription)
                },
                pinFailed: { error in
                    reported.append(.pinFailed)
                    pinMessages.append(error.localizedDescription)
                },
                trashFailed: { file, _ in reported.append(.trashFailed(file.lastPathComponent)) },
                dragFailed: { _ in reported.append(.dragFailed) }),
            dragFolder: .test(in: folder),
            fileNameTemplate: { "Shot %1$@ at %2$@" },
            timeZone: TimeZone(identifier: "UTC")!,
            copiedFeedback: copiedFeedback)
    }

    deinit {
        pasteboard.releaseGlobally()
        folder.remove()
    }

    /// Takes a screenshot `seconds` after the fixed moment, the way the capture flow does: its
    /// PNG is encoded once and handed over. Returns the name of the record.
    @discardableResult
    func capture(
        at seconds: TimeInterval, width: Int = 300, height: Int = 200, scale: CGFloat = 2,
        displayP3: Bool = false
    ) -> String {
        let id = RecentFixtures.id(secondsAfter: seconds)
        let shot = Shot(
            image: TestImages.redBlue(width: width, height: height, displayP3: displayP3),
            scale: scale)
        state.record(id, shot: shot, png: EncodedPNG(shot))
        return id
    }

    /// A regular file, the stand-in for a screenshot file the user can see. `folderName` is the
    /// folder it lives in: records made before and after the user changed the save location point
    /// into different folders.
    func screenshotFile(
        _ name: String, in folderName: String = "Desktop", content: String = "a screenshot"
    ) throws -> URL {
        let url = folder.url.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let file = url.appendingPathComponent(name)
        try Data(content.utf8).write(to: file)
        return file
    }

    /// The names of the folders of the records on disk.
    var recordsOnDisk: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: store.root.path)) ?? []).sorted()
    }

    func noteExists(for id: String) -> Bool {
        FileManager.default.fileExists(
            atPath: store.root.appendingPathComponent(id).appendingPathComponent("saved-file.json")
                .path)
    }

    /// What the folder of a record takes on disk, in bytes.
    func bytesOnDisk(of id: String) -> Int64 {
        RecentFixtures.bytes(in: store.root.appendingPathComponent(id, isDirectory: true))
    }

    /// What the record of one `capture` takes on disk, found by recording one in a harness of its
    /// own. Records of the same shape take the same room, give or take a few bytes of metadata.
    static func sizeOfARecord() async throws -> Int64 {
        let probe = try Harness()
        let id = probe.capture(at: 1)
        await probe.settle()
        return probe.bytesOnDisk(of: id)
    }

    /// Waits until nothing is running in the background any more.
    func settle(sourceLocation: SourceLocation = #_sourceLocation) async {
        await wait(sourceLocation: sourceLocation) { self.state.operations == 0 }
    }

    /// Polls until `condition` holds. The limit only decides how long a test that is wrong takes
    /// to fail; one that is right returns as soon as the condition holds. It is long because the
    /// tests of this suite share one main actor with the rest of the process: another test can
    /// hold it for seconds (M3.2b's whole run is about eight seconds), and the work that is waited
    /// for does not get its turn until it lets go, so a short limit ends the wait before that work
    /// has even started.
    func wait(
        sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
    ) async {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            if ContinuousClock.now > deadline {
                Issue.record("timed out", sourceLocation: sourceLocation)
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Takes the record of a screenshot with a note of its file, and settles.
    func captureSavedFile(
        at seconds: TimeInterval, named name: String, in folderName: String = "Desktop"
    ) async throws -> (
        id: String, file: URL
    ) {
        let id = capture(at: seconds)
        let file = try screenshotFile(name, in: folderName)
        state.fileSaved(id, file: file)
        await settle()
        return (id, file)
    }
}

@MainActor
@Suite("RecentShotsState", MainActorWorkload())
struct RecentShotsStateTests {
    private let utc = TimeZone(identifier: "UTC")!

    private func offeredTypes(_ pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        pasteboard.pasteboardItems?.first?.types ?? []
    }

    // MARK: - Recording

    @Test("a new screenshot is first in the list, with its size and a thumbnail")
    func recordPutsTheNewestFirst() async throws {
        let harness = try Harness()
        let first = harness.capture(at: 1)
        let second = harness.capture(at: 2, width: 400, height: 250)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [second, first])
        let details = try #require(harness.state.items.first?.details)
        #expect(details.pixelWidth == 400)
        #expect(details.pixelHeight == 250)
        #expect(details.scale == 2)
        #expect(details.thumbnail.width == 400)
        #expect(harness.recordsOnDisk == [first, second])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("the order is the order of the capture times, not of who finished first")
    func orderFollowsTheCaptureTime() async throws {
        let harness = try Harness()
        let older = harness.capture(at: 1, width: 40, height: 30)
        // The newer screenshot takes much longer to encode, so its record is written last.
        let newer = RecentFixtures.id(secondsAfter: 2)
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 30), scale: 2)
        let png = EncodedPNG(shot)
        harness.state.record(
            newer, shot: shot,
            png: EncodedPNG {
                Thread.sleep(forTimeInterval: 0.3)
                return try? png.data()
            })
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [newer, older])
    }

    @Test("the record keeps the PNG it was handed and never encodes one of its own")
    func recordUsesTheSharedPNG() async throws {
        let harness = try Harness()
        let encoded = CallLog<Int>()
        let handedOver = Data("the bytes of the shared PNG".utf8)
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)
        let id = RecentFixtures.id()

        harness.state.record(
            id, shot: shot,
            png: EncodedPNG {
                encoded.append(1)
                return handedOver
            })
        await harness.settle()

        #expect(encoded.values.count == 1)
        #expect(try Data(contentsOf: harness.store.originalURL(for: id)) == handedOver)
    }

    @Test(
        "recording returns at once: nothing is written, and the list is the same, until it is done")
    func recordReturnsAtOnce() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)

        // Nobody has to wait for the record: the work is only begun when the caller is done.
        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.state.operations == 1)

        await harness.settle()

        #expect(harness.state.items.map(\.id) == [id])
        #expect(harness.recordsOnDisk == [id])
    }

    @Test("a sixth screenshot leaves the popover with the newest five, and every record is kept")
    func sixthScreenshotKeepsTheOlderRecords() async throws {
        let harness = try Harness()
        let ids = (1...6).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()

        #expect(harness.state.items.map(\.id) == ids.dropFirst().reversed())
        #expect(harness.state.records.map(\.id) == ids.reversed())
        #expect(harness.recordsOnDisk == ids)
    }

    @Test("a record that no longer fits in the size limit leaves the list and the disk")
    func listDropsWhatTheStoreDeletedForItsSize() async throws {
        let size = try await Harness.sizeOfARecord()
        // Room for two records and a half.
        let harness = try Harness(
            retention: RecentRetention(
                maxAge: RecentRetention.standard.maxAge, maxBytes: 2 * size + size / 2))
        let ids = (1...3).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [ids[2], ids[1]])
        #expect(harness.state.records.map(\.id) == [ids[2], ids[1]])
        #expect(harness.recordsOnDisk == [ids[1], ids[2]])
    }

    @Test("a screenshot that is already a week old never appears in the list")
    func recordThatIsAlreadyExpiredNeverShows() async throws {
        let harness = try Harness()
        let kept = [harness.capture(at: 5), harness.capture(at: 6)]
        await harness.settle()

        // The store deletes the new record at once, because it is eight days old.
        harness.capture(at: -8 * 24 * 60 * 60)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [kept[1], kept[0]])
        #expect(harness.state.records.map(\.id) == [kept[1], kept[0]])
        #expect(harness.recordsOnDisk == kept)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a new screenshot takes the records that have expired out of the list")
    func recordTakesTheExpiredOutOfTheList() async throws {
        let harness = try Harness()
        let old = harness.capture(at: 1)
        let young = harness.capture(at: 2)
        await harness.settle()

        // The first record is exactly a week old when the next screenshot is taken.
        let week = RecentRetention.standard.maxAge
        harness.clock.move(to: RecentFixtures.moment + 1 + week)
        let fresh = harness.capture(at: week)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [fresh, young])
        #expect(harness.state.records.map(\.id) == [fresh, young])
        #expect(harness.recordsOnDisk == [young, fresh])
        #expect(!harness.recordsOnDisk.contains(old))
    }

    @Test("the records that expire leave their screenshot files where they are")
    func expiryLeavesTheScreenshotFile() async throws {
        let harness = try Harness()
        let (_, file) = try await harness.captureSavedFile(at: 1, named: "first.png")

        let week = RecentRetention.standard.maxAge
        harness.clock.move(to: RecentFixtures.moment + 1 + week)
        harness.capture(at: week)
        await harness.settle()

        #expect(harness.state.records.count == 1)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a record that cannot be written is reported, and the list is unchanged")
    func failedRecordIsReported() async throws {
        let harness = try Harness()
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: harness.folder.url.path)

        harness.capture(at: 1)
        await harness.settle()

        #expect(harness.reported.values == [.recordFailed])
        #expect(harness.state.items.isEmpty)
    }

    @Test("a screenshot whose PNG could not be encoded is reported, and nothing is written")
    func unencodablePNGIsReported() async throws {
        let harness = try Harness()
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)

        harness.state.record(RecentFixtures.id(), shot: shot, png: EncodedPNG { nil })
        await harness.settle()

        #expect(harness.reported.values == [.recordFailed])
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.state.items.isEmpty)
    }

    @Test("a new screenshot can be recorded through the recorder the capture flow holds")
    func recorderForTheCaptureFlow() async throws {
        let harness = try Harness()
        let recorder = RecentsRecorder.live(harness.state)
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)
        let id = RecentFixtures.id()
        let file = try harness.screenshotFile("flow.png")

        recorder.record(id, shot, EncodedPNG(shot))
        recorder.fileSaved(id, file)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [id])
        #expect(harness.noteExists(for: id))
    }

    // MARK: - Loading

    @Test("the records on disk are listed after loading")
    func loadListsTheRecordsOnDisk() async throws {
        let harness = try Harness()
        let ids = [3, 1, 2].map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await harness.store.add(RecentFixtures.record(id)) }

        await harness.state.load()

        #expect(harness.state.items.map(\.id) == [ids[0], ids[2], ids[1]])
    }

    @Test("a screenshot recorded before loading finished is not lost, and not listed twice")
    func recordBeforeLoadIsKept() async throws {
        let harness = try Harness()
        let old = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(old))

        let fresh = harness.capture(at: 2)
        await harness.state.load()
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [fresh, old])
    }

    @Test("a screenshot recorded after loading is first, ahead of the records that were loaded")
    func recordAfterLoadIsFirst() async throws {
        let harness = try Harness()
        let old = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(old))
        await harness.state.load()

        let fresh = harness.capture(at: 2)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [fresh, old])
    }

    @Test("with eight records on disk the popover has the newest five, and the state has all")
    func loadShowsTheNewestFiveOfManyRecords() async throws {
        let harness = try Harness()
        let ids = (1...8).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await harness.store.add(RecentFixtures.record(id)) }

        await harness.state.load()
        await harness.settle()

        #expect(harness.state.records.map(\.id) == ids.reversed())
        #expect(harness.state.items.map(\.id) == ids.suffix(5).reversed())
        // The ones the popover shows have their thumbnails decoded, so it can draw them at once.
        #expect(harness.state.items.allSatisfy { $0.details?.thumbnail.width == 120 })
        #expect(harness.recordsOnDisk == ids)
    }

    @Test("a record that is a week old is not in the state after loading, nor on disk")
    func loadDropsTheExpiredRecords() async throws {
        let harness = try Harness()
        let ids = (1...3).map { RecentFixtures.id(secondsAfter: TimeInterval($0)) }
        for id in ids { try await harness.store.add(RecentFixtures.record(id)) }

        // The first two are a week old by now, the third is a second short of it.
        harness.clock.move(to: RecentFixtures.moment + 2 + RecentRetention.standard.maxAge)
        await harness.state.load()

        #expect(harness.state.records.map(\.id) == [ids[2]])
        #expect(harness.state.items.map(\.id) == [ids[2]])
        #expect(harness.recordsOnDisk == [ids[2]])
    }

    // MARK: - Pruning

    @Test("pruning takes the records that expired since the last write off the list and the disk")
    func pruneDropsTheExpired() async throws {
        let harness = try Harness()
        let ids = (1...3).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()

        // The first two are a week old by now, the third is a second short of it. Nothing has
        // been written since, so the state has not noticed.
        harness.clock.move(to: RecentFixtures.moment + 2 + RecentRetention.standard.maxAge)
        #expect(harness.state.records.count == 3)

        await harness.state.prune()

        #expect(harness.state.records.map(\.id) == [ids[2]])
        #expect(harness.state.items.map(\.id) == [ids[2]])
        #expect(harness.recordsOnDisk == [ids[2]])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("pruning with nothing expired changes nothing")
    func pruneKeepsWhatHasNotExpired() async throws {
        let harness = try Harness()
        let ids = (1...3).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()

        await harness.state.prune()

        #expect(harness.state.records.map(\.id) == ids.reversed())
        #expect(harness.recordsOnDisk == ids)
    }

    @Test("the records that pruning removes leave their screenshot files where they are")
    func pruneLeavesTheScreenshotFile() async throws {
        let harness = try Harness()
        let (_, file) = try await harness.captureSavedFile(at: 1, named: "first.png")
        harness.clock.move(to: RecentFixtures.moment + 1 + RecentRetention.standard.maxAge)

        await harness.state.prune()

        #expect(harness.state.records.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    // MARK: - Deleting

    @Test("deleting removes the record, and moves its screenshot file to the Trash")
    func deleteTrashesTheScreenshotFile() async throws {
        let harness = try Harness()
        let (id, file) = try await harness.captureSavedFile(at: 1, named: "one.png")
        // The user has edited the file since: it is theirs to delete all the same.
        try Data("edited in another app".utf8).write(to: file)

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values == [file])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a record that knows no screenshot file is deleted without touching any file")
    func deleteWithoutAFile() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        harness.state.fileSaved(id, file: nil)
        await harness.settle()

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(!harness.noteExists(for: id))
        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a screenshot file the user has moved away is left alone, silently")
    func deleteWhenTheFileIsGone() async throws {
        let harness = try Harness()
        let (id, file) = try await harness.captureSavedFile(at: 1, named: "one.png")
        try FileManager.default.removeItem(at: file)

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a path that is a folder or a link is left alone")
    func deleteWhenThePathIsNotAFile() async throws {
        let harness = try Harness()
        let (folderID, folder) = try await harness.captureSavedFile(at: 1, named: "folder.png")
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let (linkID, link) = try await harness.captureSavedFile(at: 2, named: "link.png")
        let target = try harness.screenshotFile("target.png")
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        harness.state.delete(folderID)
        harness.state.delete(linkID)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.trashed.values.isEmpty)
        #expect(FileManager.default.fileExists(atPath: target.path))
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a Trash that refuses the file is reported once; the record is deleted all the same")
    func deleteWhenTheTrashRefuses() async throws {
        let harness = try Harness(trashRefuses: ["stuck.png"])
        let (id, file) = try await harness.captureSavedFile(at: 1, named: "stuck.png")

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values == [file])
        #expect(harness.reported.values == [.trashFailed("stuck.png")])
    }

    @Test("deleting the large one lets the next one take its place")
    func deleteShiftsTheList() async throws {
        let harness = try Harness()
        let ids = (1...3).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()

        harness.state.delete(ids[2])
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [ids[1], ids[0]])
    }

    @Test("deleting one of the newest five brings the next record up into the popover")
    func deleteBringsTheNextRecordUp() async throws {
        let harness = try Harness()
        let ids = (1...7).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()
        #expect(harness.state.items.map(\.id) == ids.suffix(5).reversed())

        harness.state.delete(ids[6])
        await harness.settle()

        // The sixth record has moved up, and its thumbnail was decoded for it.
        #expect(harness.state.items.map(\.id) == [ids[5], ids[4], ids[3], ids[2], ids[1]])
        #expect(harness.state.items.allSatisfy { $0.details?.thumbnail.width == 300 })
        #expect(harness.state.records.map(\.id) == ids.dropLast().reversed())
    }

    @Test("a record that moves up into the popover without a thumbnail that can be read is damaged")
    func pulledUpRecordWithoutAThumbnailIsDamaged() async throws {
        let harness = try Harness()
        let ids = (1...6).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()
        // The thumbnail of the oldest record is spoiled after the state has listed it.
        try Data("not an image".utf8).write(to: harness.store.thumbnailURL(for: ids[0]))

        harness.state.delete(ids[5])
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [ids[4], ids[3], ids[2], ids[1], ids[0]])
        #expect(harness.state.items.map(\.isDamaged) == [false, false, false, false, true])
        #expect(harness.state.records.last?.isDamaged == true)
    }

    @Test("deleting a record beyond the newest five leaves the popover as it is")
    func deleteBeyondTheNewestFive() async throws {
        let harness = try Harness()
        let (oldest, file) = try await harness.captureSavedFile(at: 1, named: "old.png")
        let others = (2...7).map { harness.capture(at: TimeInterval($0)) }
        await harness.settle()
        let shown = harness.state.items.map(\.id)
        #expect(harness.state.records.count == 7)

        harness.state.delete(oldest)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == shown)
        #expect(harness.state.records.map(\.id) == others.reversed())
        #expect(harness.recordsOnDisk == others)
        #expect(harness.trashed.values == [file])
    }

    @Test("when the record's folder cannot be deleted, the record stays and so does its file")
    func deleteWhenTheFolderCannotBeRemoved() async throws {
        let harness = try Harness(removeFails: true)
        let (id, _) = try await harness.captureSavedFile(at: 1, named: "one.png")

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == [id])
        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("deleting something that is not in the list, or twice, does nothing more")
    func deleteIsIdempotent() async throws {
        let harness = try Harness()
        let (id, file) = try await harness.captureSavedFile(at: 1, named: "one.png")

        harness.state.delete("20200101T000000000-00000000")
        harness.state.delete(id)
        harness.state.delete(id)
        await harness.settle()
        harness.state.delete(id)
        await harness.settle()

        #expect(harness.trashed.values == [file])
        #expect(harness.state.items.isEmpty)
    }

    @Test("clearing removes every record and moves the screenshot files that are still there")
    func clearTrashesWhatIsThere() async throws {
        let harness = try Harness()
        let (_, first) = try await harness.captureSavedFile(at: 1, named: "a.png")
        let (_, second) = try await harness.captureSavedFile(at: 2, named: "b.png")
        harness.capture(at: 3)
        let (_, fourth) = try await harness.captureSavedFile(at: 4, named: "d.png")
        try FileManager.default.removeItem(at: second)
        await harness.settle()
        #expect(harness.state.items.count == 4)

        harness.state.clear()
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values == [fourth, first])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("one file the Trash refuses does not stop the rest of a clear")
    func clearContinuesAfterARefusal() async throws {
        let harness = try Harness(trashRefuses: ["b.png"])
        let (_, first) = try await harness.captureSavedFile(at: 1, named: "a.png")
        let (_, second) = try await harness.captureSavedFile(at: 2, named: "b.png")
        let (_, third) = try await harness.captureSavedFile(at: 3, named: "c.png")

        harness.state.clear()
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values == [third, second, first])
        #expect(harness.reported.values == [.trashFailed("b.png")])
    }

    @Test("clearing deletes every record, not only the newest five the popover shows")
    func clearDeletesTheRecordsBeyondTheNewestFive() async throws {
        let harness = try Harness()
        let (_, first) = try await harness.captureSavedFile(at: 1, named: "a.png")
        let (_, second) = try await harness.captureSavedFile(at: 2, named: "b.png")
        for third in 3...8 { harness.capture(at: TimeInterval(third)) }
        await harness.settle()
        #expect(harness.state.records.count == 8)
        #expect(harness.state.items.count == 5)

        harness.state.clear()
        await harness.settle()

        #expect(harness.state.records.isEmpty)
        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        // The files of the two oldest records, which the popover never showed, are in the Trash.
        #expect(harness.trashed.values == [second, first])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("deleting a record moves the file where it was saved, in whichever folder that was")
    func deleteFollowsTheNoteAfterTheSaveLocationChanged() async throws {
        let harness = try Harness()
        let (oldID, old) = try await harness.captureSavedFile(
            at: 1, named: "old.png", in: "Desktop")
        let (newID, new) = try await harness.captureSavedFile(at: 2, named: "new.png", in: "Shots")

        harness.state.delete(oldID)
        await harness.settle()
        #expect(harness.trashed.values == [old])
        #expect(harness.state.items.map(\.id) == [newID])

        harness.state.delete(newID)
        await harness.settle()
        #expect(harness.trashed.values == [old, new])
        #expect(harness.state.items.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("clearing moves the files of every folder, as the save location may have changed")
    func clearFollowsTheNotesAfterTheSaveLocationChanged() async throws {
        let harness = try Harness()
        let (_, old) = try await harness.captureSavedFile(at: 1, named: "old.png", in: "Desktop")
        let (_, new) = try await harness.captureSavedFile(at: 2, named: "new.png", in: "Shots")
        // A folder the user once chose and has since deleted: its file is simply not there.
        let (_, lost) = try await harness.captureSavedFile(at: 3, named: "lost.png", in: "Lost")
        try FileManager.default.removeItem(at: lost.deletingLastPathComponent())

        harness.state.clear()
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values == [new, old])
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a damaged record is deleted without touching the file its note names")
    func damagedRecordIsDeletedWithoutItsFile() async throws {
        let harness = try Harness()
        let id = RecentFixtures.id(secondsAfter: 1)
        let file = try harness.screenshotFile("damaged.png")
        try await harness.store.add(RecentFixtures.record(id))
        try await harness.store.recordSavedFile(file, for: id)
        try FileManager.default.removeItem(
            at: harness.store.root.appendingPathComponent(id).appendingPathComponent("meta.json"))
        await harness.state.load()
        #expect(harness.state.items.first?.isDamaged == true)

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.items.isEmpty)
        #expect(harness.recordsOnDisk.isEmpty)
        #expect(harness.trashed.values.isEmpty)
    }

    // MARK: - The screenshot file is saved after the record

    @Test("the path of the screenshot file is noted in the record")
    func fileSavedIsNoted() async throws {
        let harness = try Harness()
        let (id, _) = try await harness.captureSavedFile(at: 1, named: "one.png")

        #expect(harness.noteExists(for: id))
    }

    @Test("a screenshot file saved before its record is written is noted all the same")
    func fileSavedBeforeTheRecord() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        let file = try harness.screenshotFile("early.png")
        // No settling in between: the record is still being written.
        harness.state.fileSaved(id, file: file)
        await harness.settle()

        #expect(harness.noteExists(for: id))
        harness.state.delete(id)
        await harness.settle()
        #expect(harness.trashed.values == [file])
    }

    @Test("a screenshot file that could not be saved is not noted")
    func failedSaveIsNotNoted() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        harness.state.fileSaved(id, file: nil)
        await harness.settle()

        #expect(!harness.noteExists(for: id))
        #expect(harness.state.items.map(\.id) == [id])
    }

    @Test("deleting before the screenshot file is saved moves the file once it is saved")
    func deleteBeforeTheFileIsSaved() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        let file = try harness.screenshotFile("late.png")

        harness.state.delete(id)
        await harness.settle()
        #expect(harness.state.items.isEmpty)
        #expect(harness.trashed.values.isEmpty)

        harness.state.fileSaved(id, file: file)
        await harness.settle()

        #expect(harness.trashed.values == [file])
        #expect(harness.recordsOnDisk.isEmpty)
    }

    @Test("deleting before the save finishes and the save failing leaves nothing to move")
    func deleteThenFailedSave() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.delete(id)
        await harness.settle()
        harness.state.fileSaved(id, file: nil)
        await harness.settle()

        #expect(harness.trashed.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a deletion that fails before the file is saved leaves the saved file alone as well")
    func failedDeletionThenSavedFile() async throws {
        let harness = try Harness(removeFails: true)
        let id = harness.capture(at: 1)
        await harness.settle()
        let file = try harness.screenshotFile("kept.png")

        harness.state.delete(id)
        await harness.settle()
        // The folder could not be deleted, so the record is still in the list.
        #expect(harness.state.items.map(\.id) == [id])

        harness.state.fileSaved(id, file: file)
        await harness.settle()

        // And it is still the record of that file: the file is noted in it, and not trashed.
        #expect(harness.trashed.values.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(harness.noteExists(for: id))
    }

    @Test("a file saved after its record expired is left alone")
    func fileSavedAfterExpiry() async throws {
        let harness = try Harness()
        let first = harness.capture(at: 1)
        await harness.settle()
        // The first record is a week old when the next screenshot is taken, and goes.
        let week = RecentRetention.standard.maxAge
        harness.clock.move(to: RecentFixtures.moment + 1 + week)
        harness.capture(at: week)
        await harness.settle()
        #expect(!harness.state.records.contains { $0.id == first })
        let file = try harness.screenshotFile("evicted.png")

        harness.state.fileSaved(first, file: file)
        await harness.settle()

        #expect(harness.trashed.values.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(!harness.noteExists(for: first))
        #expect(harness.reported.values.isEmpty)
    }

    @Test("the file of a record beyond the newest five is noted, and trashed with the record")
    func fileSavedForARecordBeyondTheNewestFive() async throws {
        let harness = try Harness()
        let oldest = harness.capture(at: 1)
        for later in 2...7 { harness.capture(at: TimeInterval(later)) }
        await harness.settle()
        #expect(!harness.state.items.contains { $0.id == oldest })
        let file = try harness.screenshotFile("late.png")

        harness.state.fileSaved(oldest, file: file)
        await harness.settle()
        #expect(harness.noteExists(for: oldest))

        harness.state.delete(oldest)
        await harness.settle()
        #expect(harness.trashed.values == [file])
    }

    // MARK: - Copying

    @Test("copying puts the original on the clipboard, with a TIFF, and shows a checkmark")
    func copyPutsTheOriginalOnThePasteboard() async throws {
        let harness = try Harness()
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)
        let png = EncodedPNG(shot)
        let original = try png.data()
        let id = RecentFixtures.id()
        harness.state.record(id, shot: shot, png: png)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()

        #expect(harness.pasteboard.data(forType: .png) == original)
        #expect(offeredTypes(harness.pasteboard) == [.png, .tiff])
        let tiff = try TestPNG.decode(try #require(harness.pasteboard.data(forType: .tiff)))
        #expect(tiff.width == 300)
        #expect(tiff.height == 200)
        #expect(harness.state.copiedID == id)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("the pasted TIFF carries the size on screen, like the one of a fresh screenshot")
    func copiedTIFFRecordsTheSizeOnScreen() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()

        // 300 x 200 pixels from a 2x display: 144 pixels per inch.
        let data = try #require(harness.pasteboard.data(forType: .tiff))
        let properties = try TestPNG.properties(of: data)
        #expect(properties[kCGImagePropertyDPIWidth] as? Double == 144)
    }

    @Test("a screenshot with as many pixels as the limit is copied as PNG alone")
    func copyOfALargeImageHasNoTIFF() async throws {
        // 300 x 200 pixels: the number of pixels is the product, not the sum of the sides.
        let harness = try Harness(tiffPixelLimit: 300 * 200)
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()

        #expect(offeredTypes(harness.pasteboard) == [.png])
    }

    @Test("the checkmark goes away by itself")
    func checkmarkGoesAway() async throws {
        let harness = try Harness(copiedFeedback: .milliseconds(30))
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()
        #expect(harness.state.copiedID == id)

        await harness.wait { harness.state.copiedID == nil }
        #expect(harness.state.copiedID == nil)
    }

    @Test("a second copy keeps the checkmark for its own full time")
    func secondCopyRestartsTheCheckmark() async throws {
        let harness = try Harness(copiedFeedback: .milliseconds(500))
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()
        try await Task.sleep(for: .milliseconds(300))
        harness.state.copy(id)
        await harness.settle()
        // The first checkmark would be gone by now.
        try await Task.sleep(for: .milliseconds(350))
        #expect(harness.state.copiedID == id)

        await harness.wait { harness.state.copiedID == nil }
        #expect(harness.state.copiedID == nil)
    }

    @Test("when the original cannot be read nothing is copied and the failure is reported")
    func copyWhenTheOriginalIsGone() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        harness.pasteboard.setString("old text", forType: .string)
        try FileManager.default.removeItem(at: harness.store.originalURL(for: id))

        harness.state.copy(id)
        await harness.settle()

        #expect(harness.reported.values == [.originalUnreadable])
        #expect(harness.pasteboard.string(forType: .string) == "old text")
        #expect(harness.state.copiedID == nil)
    }

    @Test("when macOS does not take the image the failure is reported, without a checkmark")
    func copyWhenThePasteboardRefuses() async throws {
        let harness = try Harness(pasteboardRefuses: true)
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.copy(id)
        await harness.settle()

        #expect(harness.reported.values == [.clipboardFailed])
        #expect(harness.state.copiedID == nil)
    }

    @Test("a record that is deleted no longer shows a checkmark")
    func deleteTakesTheCheckmarkAway() async throws {
        let harness = try Harness(copiedFeedback: .seconds(60))
        let id = harness.capture(at: 1)
        await harness.settle()
        harness.state.copy(id)
        await harness.settle()
        #expect(harness.state.copiedID == id)

        harness.state.delete(id)
        await harness.settle()

        #expect(harness.state.copiedID == nil)
    }

    @Test("a damaged record can be neither copied nor dragged")
    func damagedRecordHasNothingToCopy() async throws {
        let harness = try Harness()
        let id = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(id))
        try FileManager.default.removeItem(
            at: harness.store.root.appendingPathComponent(id).appendingPathComponent(
                "thumbnail.png"))
        await harness.state.load()
        harness.pasteboard.setString("old text", forType: .string)

        harness.state.copy(id)
        await harness.settle()

        #expect(harness.state.items.first?.isDamaged == true)
        #expect(harness.state.dragPromise(for: id) == nil)
        #expect(harness.pasteboard.string(forType: .string) == "old text")
        #expect(harness.reported.values.isEmpty)
    }

    // MARK: - Editing

    @Test(
        "editing hands the original, decoded and with the scale of the record, to the editor",
        arguments: [1.0, 2.0])
    func editOpensTheOriginal(scale: CGFloat) async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, width: 300, height: 200, scale: scale)
        await harness.settle()
        #expect(harness.opened.values.isEmpty)

        harness.state.edit(id)
        await harness.settle()

        let shot = try #require(harness.opened.values.first)
        #expect(harness.opened.values.count == 1)
        #expect(shot.image.width == 300)
        #expect(shot.image.height == 200)
        #expect(shot.scale == scale)
        // The picture itself: red on the left, blue on the right.
        let pixels = RenderedImage(shot.image)
        #expect(pixels.pixel(column: 10, row: 100).red > 200)
        #expect(pixels.pixel(column: 290, row: 100).blue > 200)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("editing opens the record that was asked for, not the first one of the list")
    func editOpensTheRecordThatWasAskedFor() async throws {
        let harness = try Harness()
        // Different in size and in scale, so that nothing of the other one can be mistaken for it.
        let older = harness.capture(at: 1, width: 300, height: 200, scale: 1)
        let newer = harness.capture(at: 2, width: 120, height: 80, scale: 2)
        await harness.settle()
        #expect(harness.state.items.map(\.id) == [newer, older])

        harness.state.edit(older)
        await harness.settle()
        harness.state.edit(newer)
        await harness.settle()

        let opened = harness.opened.values.map { [$0.image.width, $0.image.height, Int($0.scale)] }
        #expect(opened == [[300, 200, 1], [120, 80, 2]])
    }

    @Test("editing keeps the color profile of the screenshot")
    func editKeepsTheColorProfile() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, displayP3: true)
        await harness.settle()

        harness.state.edit(id)
        await harness.settle()

        let shot = try #require(harness.opened.values.first)
        #expect(shot.image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
    }

    @Test("editing leaves the record, the list and the clipboard as they are")
    func editChangesNothingElse() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        harness.pasteboard.setString("old text", forType: .string)
        let before = harness.state.items.map(\.id)

        harness.state.edit(id)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == before)
        #expect(harness.state.copiedID == nil)
        #expect(harness.recordsOnDisk == [id])
        #expect(harness.pasteboard.string(forType: .string) == "old text")
    }

    /// The system brings an app forward for a click, not for what the app does a moment later. The
    /// original is read in the background, so the app has to be told about the edit before that,
    /// while the click is still being handled (L4, 2026-11-24: an editor opened from the popover
    /// stayed behind the other windows).
    @Test("an edit tells the editor to come forward before the original is read")
    func editBeginsAtOnce() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()

        harness.state.edit(id)
        // Nothing has been awaited: this is still the click.
        #expect(harness.editorSteps.values == ["begin"])
        #expect(harness.opened.values.isEmpty)

        await harness.settle()
        #expect(harness.editorSteps.values == ["begin", "open"])
    }

    @Test("a failed edit tells the editor, after the alert, that nothing will open")
    func editFailureAbandons() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        try FileManager.default.removeItem(at: harness.store.originalURL(for: id))

        harness.state.edit(id)
        await harness.settle()

        // The alert first: the app is in front for it, and the focus goes back when it is gone.
        #expect(harness.editorSteps.values == ["begin", "alert", "abandon"])
    }

    @Test("a damaged record, or one that is not in the list, has nothing to edit")
    func damagedRecordHasNothingToEdit() async throws {
        let harness = try Harness()
        let id = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(id))
        try FileManager.default.removeItem(
            at: harness.store.root.appendingPathComponent(id).appendingPathComponent(
                "thumbnail.png"))
        await harness.state.load()

        harness.state.edit(id)
        harness.state.edit(RecentFixtures.id(secondsAfter: 99))
        await harness.settle()

        #expect(harness.state.items.first?.isDamaged == true)
        #expect(harness.opened.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
        // Nothing is going to open, so the app does not come forward for it either.
        #expect(harness.editorSteps.values.isEmpty)
    }

    @Test("when the original cannot be read nothing opens and the failure is reported")
    func editWhenTheOriginalIsGone() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        try FileManager.default.removeItem(at: harness.store.originalURL(for: id))

        harness.state.edit(id)
        await harness.settle()

        #expect(harness.reported.values == [.editFailed])
        #expect(harness.opened.values.isEmpty)
    }

    @Test("when the original is not an image nothing opens, and the failure names the file")
    func editWhenTheOriginalIsNotAnImage() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        let original = harness.store.originalURL(for: id)
        try Data("not a PNG".utf8).write(to: original)

        harness.state.edit(id)
        await harness.settle()

        #expect(harness.reported.values == [.editFailed])
        #expect(harness.opened.values.isEmpty)
        let message = try #require(harness.editMessages.values.first)
        #expect(message.contains(original.lastPathComponent))
    }

    // MARK: - Pinning

    /// Where the picture of the tile is on the screen, which the pin slides out of.
    private let tile = CGRect(x: 640, y: 48, width: 176, height: 112)

    @Test(
        "pinning hands Pin the original, decoded and with the scale of the record, and its PNG",
        arguments: [1.0, 2.0])
    func pinHandsOverTheOriginal(scale: CGFloat) async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, width: 300, height: 200, scale: scale)
        await harness.settle()
        #expect(harness.pinned.values.isEmpty)

        harness.state.pin(id, from: tile)
        await harness.settle()

        let pinned = try #require(harness.pinned.values.first)
        #expect(harness.pinned.values.count == 1)
        #expect(pinned.shot.image.width == 300)
        #expect(pinned.shot.image.height == 200)
        #expect(pinned.shot.scale == scale)
        // The picture itself: red on the left, blue on the right.
        let pixels = RenderedImage(pinned.shot.image)
        #expect(pixels.pixel(column: 10, row: 100).red > 200)
        #expect(pixels.pixel(column: 290, row: 100).blue > 200)
        // What the pin copies and drags out is the file of the original, byte for byte.
        let original = try Data(contentsOf: harness.store.originalURL(for: id))
        #expect(try pinned.png.data() == original)
        #expect(abs(pinned.capturedAt.timeIntervalSince(RecentFixtures.moment + 1)) < 0.01)
        #expect(pinned.tile == tile)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("pinning pins the record that was asked for, not the first one of the list")
    func pinHandsOverTheRecordThatWasAskedFor() async throws {
        let harness = try Harness()
        // Different in size and in scale, so that nothing of the other one can be mistaken for it.
        let older = harness.capture(at: 1, width: 300, height: 200, scale: 1)
        let newer = harness.capture(at: 2, width: 120, height: 80, scale: 2)
        await harness.settle()
        #expect(harness.state.items.map(\.id) == [newer, older])

        harness.state.pin(older, from: tile)
        await harness.settle()
        harness.state.pin(newer, from: tile)
        await harness.settle()

        let pinned = harness.pinned.values.map {
            [$0.shot.image.width, $0.shot.image.height, Int($0.shot.scale)]
        }
        #expect(pinned == [[300, 200, 1], [120, 80, 2]])
    }

    @Test("pinning keeps the color profile of the screenshot")
    func pinKeepsTheColorProfile() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, displayP3: true)
        await harness.settle()

        harness.state.pin(id, from: tile)
        await harness.settle()

        let pinned = try #require(harness.pinned.values.first)
        #expect(pinned.shot.image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
    }

    @Test("pinning leaves the record, the list, the clipboard and the editor as they are")
    func pinChangesNothingElse() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        harness.pasteboard.setString("old text", forType: .string)
        let before = harness.state.items.map(\.id)

        harness.state.pin(id, from: tile)
        await harness.settle()

        #expect(harness.state.items.map(\.id) == before)
        #expect(harness.state.copiedID == nil)
        #expect(harness.recordsOnDisk == [id])
        #expect(harness.pasteboard.string(forType: .string) == "old text")
        // Pin is not the editor: nothing of it comes forward, and nothing opens.
        #expect(harness.editorSteps.values.isEmpty)
        #expect(harness.opened.values.isEmpty)
    }

    @Test("a damaged record, or one that is not in the list, has nothing to pin")
    func damagedRecordHasNothingToPin() async throws {
        let harness = try Harness()
        let id = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(id))
        try FileManager.default.removeItem(
            at: harness.store.root.appendingPathComponent(id).appendingPathComponent(
                "thumbnail.png"))
        await harness.state.load()

        harness.state.pin(id, from: tile)
        harness.state.pin(RecentFixtures.id(secondsAfter: 99), from: tile)
        await harness.settle()

        #expect(harness.state.items.first?.isDamaged == true)
        #expect(harness.pinned.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("when the original cannot be read nothing is pinned and the failure is reported")
    func pinWhenTheOriginalIsGone() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        try FileManager.default.removeItem(at: harness.store.originalURL(for: id))

        harness.state.pin(id, from: tile)
        await harness.settle()

        #expect(harness.reported.values == [.pinFailed])
        #expect(harness.pinned.values.isEmpty)
    }

    @Test("when the original is not an image nothing is pinned, and the failure names the file")
    func pinWhenTheOriginalIsNotAnImage() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        let original = harness.store.originalURL(for: id)
        try Data("not a PNG".utf8).write(to: original)

        harness.state.pin(id, from: tile)
        await harness.settle()

        #expect(harness.reported.values == [.pinFailed])
        #expect(harness.pinned.values.isEmpty)
        let message = try #require(harness.pinMessages.values.first)
        #expect(message.contains(original.lastPathComponent))
    }

    // MARK: - The original, for the preview

    @Test("the original of a record comes back decoded, in its own size, with its pixels")
    func originalComesBackDecoded() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, width: 300, height: 200, scale: 2)
        await harness.settle()

        let image = try #require(await harness.state.original(of: id))

        #expect(image.width == 300)
        #expect(image.height == 200)
        // The picture itself, which the block that is drawn beforehand has not touched: red on
        // the left, blue on the right.
        let pixels = RenderedImage(image)
        #expect(pixels.pixel(column: 10, row: 100).red > 200)
        #expect(pixels.pixel(column: 290, row: 100).blue > 200)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("the original that was asked for comes back, not the first one of the list")
    func originalIsTheOneAskedFor() async throws {
        let harness = try Harness()
        let older = harness.capture(at: 1, width: 300, height: 200, scale: 1)
        let newer = harness.capture(at: 2, width: 120, height: 80, scale: 2)
        await harness.settle()

        let first = try #require(await harness.state.original(of: older))
        let second = try #require(await harness.state.original(of: newer))

        #expect(first.width == 300)
        #expect(first.height == 200)
        #expect(second.width == 120)
        #expect(second.height == 80)
    }

    @Test("an original keeps its color profile")
    func originalKeepsTheColorProfile() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, displayP3: true)
        await harness.settle()

        let image = try #require(await harness.state.original(of: id))

        #expect(image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
    }

    @Test("a picture smaller than the block that is drawn beforehand comes back whole")
    func originalSmallerThanTheBlock() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1, width: 20, height: 10, scale: 1)
        await harness.settle()

        let image = try #require(await harness.state.original(of: id))

        #expect(image.width == 20)
        #expect(image.height == 10)
    }

    @Test("a damaged record, or one that is not in the list, has no original to show")
    func damagedHasNoOriginal() async throws {
        let harness = try Harness()
        let id = RecentFixtures.id(secondsAfter: 1)
        try await harness.store.add(RecentFixtures.record(id))
        // The original is a picture that can be read: only the record being damaged keeps it
        // from being shown.
        let shot = Shot(image: TestImages.redBlue(width: 30, height: 20), scale: 1)
        try EncodedPNG(shot).data().write(to: harness.store.originalURL(for: id))
        try FileManager.default.removeItem(
            at: harness.store.root.appendingPathComponent(id).appendingPathComponent(
                "thumbnail.png"))
        await harness.state.load()
        #expect(harness.state.items.first?.isDamaged == true)

        #expect(await harness.state.original(of: id) == nil)
        #expect(await harness.state.original(of: RecentFixtures.id(secondsAfter: 99)) == nil)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("an original that is gone, or is not an image, gives nothing, and nothing is reported")
    func unreadableOriginalIsSilent() async throws {
        let harness = try Harness()
        let gone = harness.capture(at: 1)
        let broken = harness.capture(at: 2)
        await harness.settle()
        try FileManager.default.removeItem(at: harness.store.originalURL(for: gone))
        try Data("not a PNG".utf8).write(to: harness.store.originalURL(for: broken))

        #expect(await harness.state.original(of: gone) == nil)
        #expect(await harness.state.original(of: broken) == nil)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a picture that nobody waits for any more is not handed over")
    func cancelledOriginal() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()

        let task = Task { await harness.state.original(of: id) }
        task.cancel()

        #expect(await task.value == nil)
        await harness.settle()
    }

    @Test("reading an original changes nothing: not the list, the disk, the editor or Pin")
    func originalChangesNothing() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        let before = harness.state.records

        _ = await harness.state.original(of: id)
        await harness.settle()

        #expect(harness.state.records == before)
        #expect(harness.recordsOnDisk == [id])
        #expect(harness.opened.values.isEmpty)
        #expect(harness.editorSteps.values.isEmpty)
        #expect(harness.pinned.values.isEmpty)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("the rules for how long records are kept are the store's, as they stand now")
    func retentionIsTheStores() throws {
        #expect(try Harness(retention: .keeping(days: 3)).state.retention == .keeping(days: 3))
        #expect(try Harness().state.retention == .standard)
    }

    // MARK: - Dragging

    @Test("a drag carries the original, named after the capture time")
    func dragPromiseCarriesTheOriginal() async throws {
        let harness = try Harness()
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)
        let png = EncodedPNG(shot)
        let original = try png.data()
        let id = RecentFixtures.id(secondsAfter: 1)
        harness.state.record(id, shot: shot, png: png)
        await harness.settle()

        let promise = try #require(harness.state.dragPromise(for: id))
        let delegate = try #require(promise.delegate)

        // 09:31:05 UTC plus the second the fixture adds.
        #expect(
            delegate.filePromiseProvider(promise, fileNameForType: "public.png")
                == "Shot 2026-11-21 at 09.31.06.png")
        let target = harness.folder.url.appendingPathComponent("dropped.png")
        let error: Error? = await withCheckedContinuation { continuation in
            delegate.filePromiseProvider(promise, writePromiseTo: target) {
                continuation.resume(returning: $0)
            }
        }
        #expect(error == nil)
        #expect(try Data(contentsOf: target) == original)
    }

    @Test("a drag also carries the real file, written when the drag starts")
    func dragCarriesTheRealFile() async throws {
        let harness = try Harness()
        let shot = Shot(image: TestImages.redBlue(width: 300, height: 200), scale: 2)
        let png = EncodedPNG(shot)
        let original = try png.data()
        let id = RecentFixtures.id(secondsAfter: 1)
        harness.state.record(id, shot: shot, png: png)
        await harness.settle()
        let promise = try #require(harness.state.dragPromise(for: id))

        #expect(promise.writableTypes(for: harness.pasteboard).contains(.fileURL))
        let text = try #require(promise.pasteboardPropertyList(forType: .fileURL) as? String)
        let file = try #require(URL(string: text))

        #expect(file.lastPathComponent == "Shot 2026-11-21 at 09.31.06.png")
        #expect(try Data(contentsOf: file) == original)
        #expect(harness.reported.values.isEmpty)
    }

    @Test("a drag whose original cannot be read reports the failure")
    func dragWhenTheOriginalIsGone() async throws {
        let harness = try Harness()
        let id = harness.capture(at: 1)
        await harness.settle()
        // Gone before the drag starts, which is when the file is read.
        try FileManager.default.removeItem(at: harness.store.originalURL(for: id))
        let promise = try #require(harness.state.dragPromise(for: id))

        let types = promise.writableTypes(for: harness.pasteboard)

        #expect(!types.contains(.fileURL))
        #expect(harness.reported.values == [.dragFailed])
    }

    @Test("something that is not in the list cannot be dragged")
    func unknownRecordHasNoPromise() async throws {
        let harness = try Harness()
        #expect(harness.state.dragPromise(for: RecentFixtures.id()) == nil)
    }

    // MARK: - Records beyond the newest five

    @Test("copy, edit and drag work on a record the popover does not show")
    func actionsWorkOnARecordBeyondTheNewestFive() async throws {
        let harness = try Harness(copiedFeedback: .seconds(60))
        let oldest = harness.capture(at: 1, width: 300, height: 200, scale: 1)
        for later in 2...7 { harness.capture(at: TimeInterval(later)) }
        await harness.settle()
        #expect(!harness.state.items.contains { $0.id == oldest })

        harness.state.copy(oldest)
        harness.state.edit(oldest)
        await harness.settle()

        #expect(harness.pasteboard.data(forType: .png) != nil)
        #expect(harness.state.copiedID == oldest)
        let shot = try #require(harness.opened.values.first)
        #expect(shot.image.width == 300)
        #expect(shot.scale == 1)
        #expect(harness.state.dragPromise(for: oldest) != nil)
        #expect(harness.reported.values.isEmpty)
    }
}
