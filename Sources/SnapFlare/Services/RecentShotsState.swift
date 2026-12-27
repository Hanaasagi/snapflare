import AppKit
import Combine
import os

/// What the capture flow tells the recent screenshots. Closures, so tests of the flow can record
/// the calls instead of writing records.
struct RecentsRecorder {
    /// A screenshot was taken. Returns at once: the record is written in the background.
    var record: @MainActor (_ id: String, _ shot: Shot, _ png: EncodedPNG) -> Void
    /// The screenshot file of the record `id` was saved at `file`, or could not be saved (nil).
    var fileSaved: @MainActor (_ id: String, _ file: URL?) -> Void
}

extension RecentsRecorder {
    @MainActor
    static func live(_ state: RecentShotsState) -> RecentsRecorder {
        RecentsRecorder(
            record: { state.record($0, shot: $1, png: $2) },
            fileSaved: { state.fileSaved($0, file: $1) })
    }
}

/// The recent screenshots, and what the user can do with them: edit, copy, drag out, delete,
/// clear. The popover shows the newest few of them. See F-010 and F-013.
///
/// The records live in memory: all of them, which after a week can be hundreds, each only a time
/// and a size. They are read from disk once, at launch, and after that only change through what
/// the app itself does, so opening the popover never touches the disk. Only the newest
/// `RecentStore.limit` keep a decoded thumbnail, because those are what the popover draws. The
/// slow work (encoding, making thumbnails, reading and writing files, the Trash) runs off the main
/// thread; what comes back is applied here.
@MainActor
final class RecentShotsState: ObservableObject {
    /// Where the state reports what went wrong. The app turns each of them into an alert.
    struct Reporter {
        /// A record could not be written.
        var recordFailed: @MainActor (any Error) -> Void
        /// The original of a screenshot could not be read, so it could not be copied.
        var originalUnreadable: @MainActor (any Error) -> Void
        /// macOS did not take the image onto the pasteboard.
        var clipboardFailed: @MainActor (any Error) -> Void
        /// The original of a screenshot could not be read or decoded, so the editor did not open.
        var editFailed: @MainActor (any Error) -> Void
        /// The original of a screenshot could not be read or decoded, so it was not pinned.
        var pinFailed: @MainActor (any Error) -> Void
        /// The screenshot file of a deleted record could not be moved to the Trash.
        var trashFailed: @MainActor (_ file: URL, _ error: any Error) -> Void
        /// A drag could not deliver its file. Called on whatever thread notices.
        var dragFailed: @Sendable (any Error) -> Void

        /// Reports nothing. For previews.
        static let silent = Reporter(
            recordFailed: { _ in }, originalUnreadable: { _ in }, clipboardFailed: { _ in },
            editFailed: { _ in }, pinFailed: { _ in }, trashFailed: { _, _ in },
            dragFailed: { _ in })
    }

    enum Failure: LocalizedError {
        case thumbnailFailed

        var errorDescription: String? {
            String(
                localized: "recents.error.thumbnailFailed",
                bundle: .snapflare(matching: LanguageStore.currentLocale),
                locale: LanguageStore.currentLocale)
        }
    }

    /// Every record that is kept, newest first. Each is only a time and a size, without a picture.
    @Published private(set) var records: [RecentRecord] = []
    /// The decoded thumbnails of the newest `RecentStore.limit` records, by name. No other record
    /// keeps one: the decoded thumbnails of hundreds of records would take hundreds of megabytes.
    @Published private var pictures: [String: CGImage] = [:]
    /// What the popover shows: the newest `RecentStore.limit` records, each with its decoded
    /// thumbnail. A record whose thumbnail is still being decoded is left out until it is there.
    var items: [RecentItem] {
        records.prefix(RecentStore.limit).compactMap { $0.item(thumbnail: pictures[$0.id]) }
    }
    /// The record whose copy button shows a checkmark.
    @Published private(set) var copiedID: String?
    /// How many background operations are running. Tests wait for it to reach zero.
    private(set) var operations = 0

    private let store: RecentStore
    private let trash: SavedFileTrash
    private let copyToClipboard:
        @MainActor (EncodedPNG, Int, @escaping @Sendable () -> Data?) throws -> Void
    private let beginOpeningEditor: @MainActor () -> Void
    private let openEditor: @MainActor (Shot) -> Void
    private let abandonOpeningEditor: @MainActor () -> Void
    private let pinShot:
        @MainActor (_ shot: Shot, _ png: EncodedPNG, _ capturedAt: Date, _ tile: CGRect) -> Void
    private let reporter: Reporter
    private let dragFolder: DragOutFolder
    private let fileNameTemplate: @Sendable () -> String
    private let timeZone: TimeZone
    private let copiedFeedback: Duration

    /// The initial read, kept so that a record that is written meanwhile waits for it.
    private var loading: Task<Void, Never>?
    /// The writes that are running, by record.
    private var writing: [String: Task<Void, Never>] = [:]
    /// The records whose screenshot file is not saved and noted yet.
    private var saving: Set<String> = []
    /// The records the user deleted while their screenshot file was not saved and noted yet. The
    /// file is moved to the Trash when it is. A record that was pushed out instead is not here.
    private var removedWhileSaving: Set<String> = []
    /// The records that are being deleted right now.
    private var removing: Set<String> = []
    /// The records whose thumbnail is being decoded right now, because they moved up into the
    /// newest few.
    private var pulling: Set<String> = []
    private var copiedToken = 0
    /// What the latest drag carries. The receiver may ask for the file after the drag is over.
    private var retainedPromise: ScreenshotFilePromise?

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "recents")

    /// - Parameters:
    ///   - store: Where the records are kept.
    ///   - trash: How a screenshot file goes to the Trash. Has no default on purpose: a test that
    ///     forgot to pass one must not move files into the real Trash.
    ///   - copyToClipboard: Puts an image on the pasteboard: its PNG, its number of pixels and a
    ///     way to make its TIFF. See `ClipboardWriter`.
    ///   - beginOpeningEditor: Called when an edit starts, before the original is read, while the
    ///     click is still being handled. The editor comes forward then, because the system does
    ///     not bring an app forward for what happens a moment after a click. No default, so that
    ///     the app cannot forget it.
    ///   - openEditor: Opens a screenshot in the editor. Has no default, so that the app cannot
    ///     forget to say what Edit does.
    ///   - abandonOpeningEditor: Called when the original could not be read, so `openEditor` will
    ///     not be called after all.
    ///   - pinShot: Pins a screenshot to the screen (F-105): the screenshot, its PNG, the moment
    ///     it was taken, and where the picture of its tile is on the screen, which the pin slides
    ///     out of. Has no default, so that the app cannot forget to say what Pin does.
    ///   - dragFolder: Where the real file of a drag goes.
    ///   - fileNameTemplate: The template of the name of a dragged file, see `ScreenshotNaming`.
    ///   - timeZone: The time zone the name of a dragged file shows.
    ///   - copiedFeedback: How long the copy button shows its checkmark.
    init(
        store: RecentStore,
        trash: SavedFileTrash,
        copyToClipboard:
            @escaping @MainActor (EncodedPNG, Int, @escaping @Sendable () -> Data?) throws -> Void,
        beginOpeningEditor: @escaping @MainActor () -> Void,
        openEditor: @escaping @MainActor (Shot) -> Void,
        abandonOpeningEditor: @escaping @MainActor () -> Void,
        pinShot:
            @escaping @MainActor (
                _ shot: Shot, _ png: EncodedPNG, _ capturedAt: Date, _ tile: CGRect
            ) -> Void,
        reporter: Reporter,
        dragFolder: DragOutFolder = .live,
        fileNameTemplate: @escaping @Sendable () -> String = {
            String(localized: "file.screenshot.name", bundle: .snapflare)
        },
        timeZone: TimeZone = .autoupdatingCurrent,
        copiedFeedback: Duration = .milliseconds(1200)
    ) {
        self.store = store
        self.trash = trash
        self.copyToClipboard = copyToClipboard
        self.beginOpeningEditor = beginOpeningEditor
        self.openEditor = openEditor
        self.abandonOpeningEditor = abandonOpeningEditor
        self.pinShot = pinShot
        self.reporter = reporter
        self.dragFolder = dragFolder
        self.fileNameTemplate = fileNameTemplate
        self.timeZone = timeZone
        self.copiedFeedback = copiedFeedback
    }

    /// A state that shows `items` and writes nothing anywhere, for previews. Its buttons work on
    /// the records in memory only. It is for at most `RecentStore.limit` items, which is all a
    /// state shows.
    static func preview(items: [RecentItem], copiedID: String? = nil) -> RecentShotsState {
        let state = RecentShotsState(
            store: RecentStore(
                root: FileManager.default.temporaryDirectory
                    .appendingPathComponent("snapflare-preview-\(UUID().uuidString)")),
            trash: SavedFileTrash { _ in },
            copyToClipboard: { _, _, _ in },
            beginOpeningEditor: {},
            openEditor: { _ in },
            abandonOpeningEditor: {},
            pinShot: { _, _, _, _ in },
            reporter: .silent)
        state.records = items.map(RecentRecord.init)
        state.pictures = Dictionary(
            items.compactMap { item in item.details.map { (item.id, $0.thumbnail) } },
            uniquingKeysWith: { first, _ in first })
        state.copiedID = copiedID
        return state
    }

    // MARK: - Loading

    /// Reads the records from disk. Done once, at launch, off the main thread. A record that was
    /// written meanwhile stays in the list.
    func load() async {
        if loading == nil {
            loading = Task { [store] in
                // Only the thumbnails of the records the popover shows are decoded.
                let loaded = await store.load(decodingNewest: RecentStore.limit)
                merge(loaded)
            }
        }
        await loading?.value
    }

    private func merge(_ loaded: RecentStore.Loaded) {
        var byID = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for record in loaded.records where byID[record.id] == nil {
            byID[record.id] = record
        }
        records = byID.values.sorted { $0.id > $1.id }
        for (id, picture) in loaded.pictures where pictures[id] == nil {
            pictures[id] = picture
        }
        settlePictures()
    }

    // MARK: - Expiry

    /// Deletes the records that have expired, or no longer fit, from disk and takes them out of
    /// the list. Their screenshot files stay. The store does this by itself when it loads and with
    /// each record it writes, but a record can expire in between, so the drawer asks for it each
    /// time it opens (F-013).
    func prune() async {
        // A load that is under way would read the same records again.
        await loading?.value
        let expired = await store.prune()
        guard !expired.isEmpty else { return }
        drop(expired)
        settlePictures()
    }

    // MARK: - Recording

    /// Writes the record of a new screenshot in the background: the original (the PNG the
    /// clipboard and the screenshot file use too, not encoded again), a thumbnail and the
    /// metadata. Returns at once. When it is done the record is first in the list, and the records
    /// that have expired or no longer fit (`RecentRetention`) are gone.
    func record(_ id: String, shot: Shot, png: EncodedPNG) {
        saving.insert(id)
        operations += 1
        #if DEBUG
            let started = ContinuousClock.now
        #endif
        writing[id] = Task { [store] in
            defer {
                writing[id] = nil
                operations -= 1
            }
            await loading?.value
            do {
                let prepared = try await Task.detached(priority: .utility) {
                    try Self.prepare(id, shot: shot, png: png)
                }.value
                let evicted = try await store.add(prepared.record)
                insert(prepared, evicted: evicted)
                #if DEBUG
                    log.info(
                        "recent screenshot recorded: \(id, privacy: .public) in \((ContinuousClock.now - started).milliseconds, format: .fixed(precision: 1)) ms"
                    )
                #endif
            } catch {
                log.error(
                    "recent screenshot not recorded: \(error.localizedDescription, privacy: .public)"
                )
                reporter.recordFailed(error)
            }
        }
    }

    private struct Prepared: Sendable {
        let record: RecentStore.NewRecord
        let thumbnail: CGImage
    }

    /// The slow part of a record: waits for the PNG and makes the thumbnail.
    private nonisolated static func prepare(
        _ id: String, shot: Shot, png: EncodedPNG
    ) throws -> Prepared {
        let original = try png.data()
        guard let thumbnail = RecentThumbnail.make(from: shot.image),
            let thumbnailData = RecentThumbnail.encode(thumbnail)
        else { throw Failure.thumbnailFailed }
        let record = RecentStore.NewRecord(
            id: id, original: original, thumbnail: thumbnailData,
            pixelWidth: shot.image.width, pixelHeight: shot.image.height,
            scale: Double(shot.scale))
        return Prepared(record: record, thumbnail: thumbnail)
    }

    private func insert(_ prepared: Prepared, evicted: [String]) {
        let id = prepared.record.id
        drop(evicted)
        if !evicted.contains(id), let capturedAt = RecentID.date(of: id) {
            records.append(
                RecentRecord(
                    id: id, capturedAt: capturedAt,
                    details: RecentRecord.Details(
                        pixelWidth: prepared.record.pixelWidth,
                        pixelHeight: prepared.record.pixelHeight, scale: prepared.record.scale)))
            records.sort { $0.id > $1.id }
            pictures[id] = prepared.thumbnail
        }
        settlePictures()
    }

    /// Takes records out of the list, with their pictures.
    private func drop(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        records.removeAll { ids.contains($0.id) }
        pictures = pictures.filter { !ids.contains($0.key) }
    }

    /// Brings the pictures in line with the records: only the newest `RecentStore.limit` have
    /// one. The pictures of the others are dropped; the ones that are missing, because a record
    /// moved up when another went, are decoded in the background.
    private func settlePictures() {
        let shown = records.prefix(RecentStore.limit)
        let names = Set(shown.map(\.id))
        if pictures.keys.contains(where: { !names.contains($0) }) {
            pictures = pictures.filter { names.contains($0.key) }
        }
        for record in shown
        where !record.isDamaged && pictures[record.id] == nil && !pulling.contains(record.id)
            && !removing.contains(record.id)
        {
            pullPicture(of: record.id)
        }
    }

    private func pullPicture(of id: String) {
        pulling.insert(id)
        operations += 1
        Task { [store] in
            defer {
                pulling.remove(id)
                operations -= 1
            }
            let picture = await store.thumbnail(of: id)
            // The record may be gone by now, or no longer one of the newest.
            guard let index = records.firstIndex(where: { $0.id == id }) else { return }
            guard let picture else {
                // The thumbnail cannot be read: the record is damaged after all.
                records[index] = RecentRecord(
                    id: id, capturedAt: records[index].capturedAt, details: nil)
                return
            }
            if index < RecentStore.limit {
                pictures[id] = picture
            }
        }
    }

    /// Tells the state where the screenshot file of a record was saved, or that it could not be
    /// saved (nil), so that the file is only noted when it exists.
    ///
    /// The path is noted in the record, so that deleting the record can find the file. The save
    /// can finish before the record is written; then this waits for it. When the user deleted
    /// the record before the file was saved, the file is moved to the Trash now: nothing was
    /// there for the deletion to find. A file whose record was pushed out by newer ones is left
    /// alone.
    func fileSaved(_ id: String, file: URL?) {
        operations += 1
        Task {
            defer {
                saving.remove(id)
                removedWhileSaving.remove(id)
                operations -= 1
            }
            guard let file else { return }
            if let write = writing[id] {
                await write.value
            }
            if records.contains(where: { $0.id == id }) {
                do {
                    try await store.recordSavedFile(file, for: id)
                } catch {
                    log.error(
                        "could not note the screenshot file of \(id, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
            if removedWhileSaving.contains(id) {
                await trashSavedFile(file)
            }
        }
    }

    // MARK: - Deleting

    /// Deletes a record: its private copies at once, and its screenshot file into the Trash when
    /// the record knows one and there is a regular file at that path. No confirmation: the file
    /// can be put back from the Trash.
    func delete(_ id: String) {
        guard let record = records.first(where: { $0.id == id }) else { return }
        remove([record])
    }

    /// Deletes every record, each as `delete` does: not only the few the popover shows.
    func clear() {
        remove(records)
    }

    private func remove(_ targets: [RecentRecord]) {
        let fresh = targets.filter { !removing.contains($0.id) }
        guard !fresh.isEmpty else { return }
        for record in fresh {
            removing.insert(record.id)
            if saving.contains(record.id) {
                removedWhileSaving.insert(record.id)
            }
        }
        operations += 1
        Task {
            defer { operations -= 1 }
            for record in fresh {
                await removeRecord(record)
                removing.remove(record.id)
            }
        }
    }

    private func removeRecord(_ record: RecentRecord) async {
        do {
            let saved = try await store.remove(record.id)
            drop([record.id])
            // The next record may have moved up into the newest few.
            settlePictures()
            if copiedID == record.id {
                copiedID = nil
            }
            // A damaged record cannot say which screenshot it was, so its file is left alone.
            if !record.isDamaged, let saved {
                await trashSavedFile(saved)
            }
        } catch {
            log.error(
                "could not delete the record \(record.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            // The record stays, and so does its file.
            removedWhileSaving.remove(record.id)
        }
    }

    private func trashSavedFile(_ file: URL) async {
        let trash = trash
        let outcome = await Task.detached(priority: .utility) { trash.run(file) }.value
        switch outcome {
        case .trashed:
            #if DEBUG
                log.info(
                    "screenshot file moved to the Trash: \(file.lastPathComponent, privacy: .public)"
                )
            #endif
        case .skipped(let reason):
            #if DEBUG
                log.info(
                    "screenshot file left alone (\(String(describing: reason), privacy: .public)): \(file.lastPathComponent, privacy: .public)"
                )
            #endif
        case .failed(let error):
            log.error(
                "screenshot file not moved to the Trash: \(file.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            // Not awaited: the alert is modal, and the rest of a clear must not wait for it.
            operations += 1
            Task {
                defer { operations -= 1 }
                reporter.trashFailed(file, error)
            }
        }
    }

    // MARK: - Copying

    /// Puts the original of a record on the clipboard, as the screenshot was put there when it
    /// was taken. The button of the record shows a checkmark for a moment.
    func copy(_ id: String) {
        guard let record = records.first(where: { $0.id == id }), let details = record.details
        else { return }
        let url = store.originalURL(for: id)
        let pixelCount = details.pixelWidth * details.pixelHeight
        let scale = details.scale
        operations += 1
        Task {
            defer { operations -= 1 }
            let data: Data
            do {
                data = try await Task.detached(priority: .userInitiated) {
                    try Data(contentsOf: url)
                }.value
            } catch {
                log.error(
                    "original of \(id, privacy: .public) not readable: \(error.localizedDescription, privacy: .public)"
                )
                reporter.originalUnreadable(error)
                return
            }
            do {
                try copyToClipboard(EncodedPNG { data }, pixelCount) {
                    Self.tiff(fromPNG: data, scale: scale)
                }
                showCopied(id)
            } catch {
                log.error(
                    "recent screenshot not copied: \(error.localizedDescription, privacy: .public)")
                reporter.clipboardFailed(error)
            }
        }
    }

    /// The TIFF of a PNG, which records the size the image has on screen (144 pixels per inch
    /// for a 2x display) so that apps do not paste a Retina screenshot at twice its size.
    private nonisolated static func tiff(fromPNG data: Data, scale: Double) -> Data? {
        guard let bitmap = NSBitmapImageRep(data: data) else { return nil }
        bitmap.size = CGSize(
            width: Double(bitmap.pixelsWide) / scale, height: Double(bitmap.pixelsHigh) / scale)
        return bitmap.tiffRepresentation
    }

    private func showCopied(_ id: String) {
        copiedID = id
        copiedToken += 1
        let token = copiedToken
        let feedback = copiedFeedback
        Task {
            try? await Task.sleep(for: feedback)
            // A later copy has its own checkmark to take back.
            if copiedToken == token {
                copiedID = nil
            }
        }
    }

    // MARK: - Editing

    /// Opens the original of a record in the editor, which is not the screenshot file: that may
    /// have been moved, and the editor never writes to the record. The original is read and
    /// decoded off the main thread, and the editor opens when that is done. A record that is
    /// damaged, or is not in the list, does nothing. When the original cannot be read or decoded
    /// nothing opens and the failure is reported. The editor is told at once, before the reading
    /// starts, so that it comes forward during the click (`beginOpeningEditor`).
    func edit(_ id: String) {
        guard let record = records.first(where: { $0.id == id }), let details = record.details
        else { return }
        let url = store.originalURL(for: id)
        let scale = CGFloat(details.scale)
        operations += 1
        #if DEBUG
            let clicked = ContinuousClock.now
        #endif
        // Before anything is read, while the click is still being handled: the system brings an
        // app forward for a click, not for what the app does when the original has been read a
        // moment later.
        beginOpeningEditor()
        #if DEBUG
            let announced = ContinuousClock.now
        #endif
        Task {
            defer { operations -= 1 }
            do {
                #if DEBUG
                    let reading = ContinuousClock.now
                #endif
                let image = try await Task.detached(priority: .userInitiated) {
                    try Self.decodeOriginal(at: url)
                }.value
                #if DEBUG
                    let decoded = ContinuousClock.now
                #endif
                openEditor(Shot(image: image, scale: scale))
                #if DEBUG
                    // The time from the click to the editor, and the four stretches it is made
                    // of, which add up to it: no part of the total is left without a name. The
                    // wait for the reading to start is what the main thread does between
                    // announcing the editor and getting to this task.
                    let opened = ContinuousClock.now
                    log.info(
                        """
                        original of \(id, privacy: .public): editor opened \
                        \((opened - clicked).milliseconds, format: .fixed(precision: 1)) ms after the click = \
                        \((announced - clicked).milliseconds, format: .fixed(precision: 1)) ms announcing the editor + \
                        \((reading - announced).milliseconds, format: .fixed(precision: 1)) ms waiting for the reading to start + \
                        \((decoded - reading).milliseconds, format: .fixed(precision: 1)) ms reading and decoding + \
                        \((opened - decoded).milliseconds, format: .fixed(precision: 1)) ms opening the editor
                        """)
                #endif
            } catch {
                log.error(
                    "original of \(id, privacy: .public) not opened: \(error.localizedDescription, privacy: .public)"
                )
                // The alert first: the app is in front for it, and the focus goes back after.
                reporter.editFailed(error)
                abandonOpeningEditor()
            }
        }
    }

    /// The picture of an original, in its own pixels and color space. It is decoded here, not
    /// when it is first drawn, so the editor does not wait for it on the main thread.
    private nonisolated static func decodeOriginal(at url: URL) throws -> CGImage {
        try readOriginal(at: url).image
    }

    /// The bytes of an original and the picture decoded from them, in its own pixels and color
    /// space.
    private nonisolated static func readOriginal(
        at url: URL
    ) throws -> (data: Data, image: CGImage) {
        let data = try Data(contentsOf: url)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path])
        }
        return (data, image)
    }

    // MARK: - Pinning

    /// Pins the original of a record to the screen (F-105). It is read and decoded off the main
    /// thread, as it is for the editor, and handed to `pinShot` with the PNG bytes it was read
    /// from, which the pin copies and drags out as they are. `tile` is where the picture of the
    /// record's tile is on the screen: the pin slides out of it. A record that is damaged, or is
    /// not in the list, does nothing. When the original cannot be read or decoded nothing is
    /// pinned and the failure is reported.
    func pin(_ id: String, from tile: CGRect) {
        guard let record = records.first(where: { $0.id == id }), let details = record.details
        else { return }
        let url = store.originalURL(for: id)
        let scale = CGFloat(details.scale)
        let capturedAt = record.capturedAt
        operations += 1
        Task {
            defer { operations -= 1 }
            do {
                let original = try await Task.detached(priority: .userInitiated) {
                    try Self.readOriginal(at: url)
                }.value
                let data = original.data
                pinShot(
                    Shot(image: original.image, scale: scale), EncodedPNG { data }, capturedAt,
                    tile)
            } catch {
                log.error(
                    "original of \(id, privacy: .public) not pinned: \(error.localizedDescription, privacy: .public)"
                )
                reporter.pinFailed(error)
            }
        }
    }

    // MARK: - Peeking

    /// The original of a record, decoded, for the preview of its tile (F-013 "空格预览"). It is
    /// read and decoded off the main thread, in its own pixels and color space, and a small
    /// block of it is drawn there too, where nobody sees it: the pixels of a decoded picture are
    /// only expanded when it is first drawn, which costs as much as the decoding, and the
    /// preview would pay that on the main thread (ADR-034).
    ///
    /// Nil when the record is damaged or not in the list, when the caller no longer waits for
    /// the picture, and when the original cannot be read or decoded. That is logged and goes no
    /// further: a preview is a glance, and an alert would say more than the failure deserves.
    func original(of id: String) async -> CGImage? {
        guard !Task.isCancelled, let record = records.first(where: { $0.id == id }),
            !record.isDamaged
        else { return nil }
        let url = store.originalURL(for: id)
        operations += 1
        defer { operations -= 1 }
        do {
            let image = try await Task.detached(priority: .userInitiated) {
                let image = try Self.decodeOriginal(at: url)
                Self.prime(image)
                return image
            }.value
            return Task.isCancelled ? nil : image
        } catch {
            log.error(
                "original of \(id, privacy: .public) not shown: \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    /// Draws a block of `image`, small and from its middle, into a bitmap that is thrown away.
    private nonisolated static func prime(_ image: CGImage) {
        let side = 64
        let width = min(side, image.width)
        let height = min(side, image.height)
        let block = CGRect(x: 0, y: (image.height - height) / 2, width: width, height: height)
        guard let part = image.cropping(to: block),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    /// How long records are kept and how much room they may take, as the store has them now:
    /// the days are a setting, which can change while the app runs.
    var retention: RecentRetention { store.currentRetention }

    // MARK: - Dragging

    /// What a drag out of the record carries: the promise of a PNG file and the file itself,
    /// the same as the thumbnail of a new screenshot (ADR-013), with the original of the record
    /// as the content. Nil for a record that is damaged, which cannot be dragged.
    func dragPromise(for id: String) -> ScreenshotFilePromise? {
        guard let record = records.first(where: { $0.id == id }), !record.isDamaged else {
            return nil
        }
        let url = store.originalURL(for: id)
        let promise = ScreenshotFilePromise(
            png: EncodedPNG { try? Data(contentsOf: url) },
            capturedAt: record.capturedAt, template: fileNameTemplate(), timeZone: timeZone,
            folder: dragFolder, onFailure: reporter.dragFailed)
        retainedPromise = promise
        return promise
    }
}

extension Duration {
    fileprivate var milliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
