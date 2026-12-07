import CoreGraphics
import Foundation
import os

/// The records of the recent screenshots, kept as folders on disk. See F-010 and ADR-015.
///
/// A record is a folder named by `RecentID` that holds `original.png` (the PNG of the screenshot,
/// as it was put on the clipboard), `thumbnail.png`, `meta.json` and, once the screenshot file is
/// saved, `saved-file.json`. `meta.json` is written last, so a record that was cut short has none.
/// There is no index and no database: the folders are the list, and sorting their names sorts
/// them by time.
///
/// Everything here is private data of the app, which it keeps tidy on its own: a record is deleted
/// when it is a week old, and the oldest ones are deleted when all of them together take more
/// than a gigabyte (`RecentRetention`). The screenshot files the user sees are never touched by
/// this type, only remembered by path.
///
/// All disk work runs one task at a time inside the actor, so callers do the slow work (encoding,
/// making the thumbnail) before they call `add`.
actor RecentStore {
    /// How many of the newest records the popover shows, and so how many the state keeps decoded.
    /// It is not how many records are kept, which `RecentRetention` decides. It goes away with the
    /// popover.
    static let limit = 5

    /// Everything that goes into a new record, already encoded.
    struct NewRecord: Sendable {
        /// A name made by `RecentID`; it carries the capture time.
        let id: String
        /// The PNG of the screenshot.
        let original: Data
        /// The PNG of the thumbnail.
        let thumbnail: Data
        let pixelWidth: Int
        let pixelHeight: Int
        let scale: Double
    }

    /// What `load` found.
    struct Loaded: Sendable {
        /// Every record that is kept, newest first. One that cannot be read is in the list as a
        /// damaged one.
        let records: [RecentRecord]
        /// The decoded thumbnails of the newest records that could be read, by name: of as many
        /// records as `load` was asked to decode, counted from the newest.
        let pictures: [String: CGImage]
    }

    enum Failure: Error, Equatable {
        /// A name that is not the name of a record. It is refused before it can become a path.
        case invalidID(String)
    }

    /// Why a record counts as damaged.
    private enum Damage: Error {
        case noMeta
        case unreadableMeta
        case noOriginal
        case noThumbnail
        case unreadableThumbnail
    }

    private struct Meta: Codable {
        let capturedAt: Date
        let pixelWidth: Int
        let pixelHeight: Int
        let scale: Double
    }

    private struct SavedFileNote: Codable {
        let path: String
    }

    private enum FileName {
        static let original = "original.png"
        static let thumbnail = "thumbnail.png"
        static let meta = "meta.json"
        static let savedFile = "saved-file.json"
    }

    /// A record on disk: what the retention rules need to know about it.
    private struct Found {
        let id: String
        let capturedAt: Date
        let bytes: Int64
    }

    /// The folder that holds one folder per record.
    nonisolated let root: URL
    private let retention: @Sendable () -> RecentRetention
    private let now: @Sendable () -> Date
    private let removeItem: @Sendable (URL) throws -> Void
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "recents")

    /// - Parameters:
    ///   - root: The folder that holds the records. It does not have to exist yet.
    ///   - retention: How long the records are kept and how much room they may take, asked for
    ///     each time the rules are applied: the days are a setting, which can change while the
    ///     app runs. It may be called from any thread.
    ///   - now: The time the age of a record is counted to. Tests replace it with a clock they
    ///     can move.
    ///   - removeItem: How a folder is deleted. Tests replace it to make deleting fail.
    init(
        root: URL,
        retention: @escaping @Sendable () -> RecentRetention,
        now: @escaping @Sendable () -> Date = { Date() },
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) {
        self.root = root
        self.retention = retention
        self.now = now
        self.removeItem = removeItem
    }

    /// A store whose rules never change. `retention` is as above, given once.
    init(
        root: URL,
        retention: RecentRetention = .standard,
        now: @escaping @Sendable () -> Date = { Date() },
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) {
        self.init(root: root, retention: { retention }, now: now, removeItem: removeItem)
    }

    /// The rules as they stand now. The days can change while the app runs, so this asks again
    /// each time, and a caller that needs the rules does not keep them. Callable from anywhere,
    /// like `originalURL(for:)`.
    nonisolated var currentRetention: RecentRetention { retention() }

    /// Where the PNG of a record is, or would be. A plain path, so the caller can read it from
    /// anywhere without waiting for the store.
    nonisolated func originalURL(for id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(FileName.original)
    }

    /// Where the thumbnail of a record is, or would be. A plain path, like `originalURL(for:)`.
    nonisolated func thumbnailURL(for id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(FileName.thumbnail)
    }

    // MARK: - Reading

    /// The records on disk, newest first. The ones that are expired, or that do not fit in the
    /// size limit, are deleted on the way and are not in the list. A record that cannot be read
    /// is in the list as a damaged one.
    ///
    /// - Parameter count: For how many of the newest records the thumbnail is decoded and handed
    ///   back as well, which is slow. The others are only checked for being an image. A record
    ///   whose thumbnail cannot be decoded is damaged.
    func load(decodingNewest count: Int = 0) -> Loaded {
        var records: [RecentRecord] = []
        var pictures: [String: CGImage] = [:]
        for (index, found) in applyRetention().kept.enumerated() {
            let (record, picture) = read(found, decoding: index < count)
            records.append(record)
            pictures[found.id] = picture
        }
        return Loaded(records: records, pictures: pictures)
    }

    /// The decoded thumbnail of a record, or nil when the record has none that can be read.
    func thumbnail(of id: String) -> CGImage? {
        guard RecentID.date(of: id) != nil,
            let data = try? Data(contentsOf: thumbnailURL(for: id))
        else { return nil }
        return RecentThumbnail.decode(data)
    }

    // MARK: - Writing

    /// Writes a record, then deletes the records that are expired or no longer fit.
    ///
    /// If writing fails, the folder made for it is deleted again and the error is thrown. When
    /// the deleting fails as well, what is left is a damaged record, which the list shows as such.
    ///
    /// - Returns: The names of the records that were deleted because of the retention rules, oldest
    ///   first. They can include the new one, when it is already a week old.
    @discardableResult
    func add(_ record: NewRecord) throws -> [String] {
        guard let capturedAt = RecentID.date(of: record.id) else {
            throw Failure.invalidID(record.id)
        }
        let directory = directory(of: record.id)
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try record.original.write(to: directory.appendingPathComponent(FileName.original))
            try record.thumbnail.write(to: directory.appendingPathComponent(FileName.thumbnail))
            let meta = Meta(
                capturedAt: capturedAt, pixelWidth: record.pixelWidth,
                pixelHeight: record.pixelHeight, scale: record.scale)
            try encode(meta).write(to: directory.appendingPathComponent(FileName.meta))
        } catch {
            if FileManager.default.fileExists(atPath: directory.path) {
                do {
                    try removeItem(directory)
                } catch let cleanupError {
                    log.error(
                        "could not take back the record \(record.id, privacy: .public): \(cleanupError.localizedDescription, privacy: .public)"
                    )
                }
            }
            throw error
        }
        return prune()
    }

    /// Deletes the records that are expired or no longer fit, as `add` does after a write.
    ///
    /// - Returns: The names of the records that were deleted, oldest first. A record whose folder
    ///   cannot be deleted is not among them; it is tried again the next time.
    @discardableResult
    func prune() -> [String] {
        applyRetention().deleted
    }

    /// Remembers where the screenshot file of a record was saved, so that deleting the record can
    /// find it. Throws when the record does not exist.
    func recordSavedFile(_ file: URL, for id: String) throws {
        let directory = try checkedDirectory(of: id)
        try encode(SavedFileNote(path: file.path))
            .write(to: directory.appendingPathComponent(FileName.savedFile))
    }

    /// Deletes a record's folder: the private copies only.
    ///
    /// - Returns: Where the screenshot file of the record was saved, when the record knows.
    ///   Nil when it does not, or when there was no such record. What to do with that file is
    ///   up to the caller.
    /// - Throws: When the folder cannot be deleted. The record is then still there.
    func remove(_ id: String) throws -> URL? {
        let directory = try checkedDirectory(of: id)
        guard FileManager.default.fileExists(atPath: directory.path) else { return nil }
        let saved = savedFile(in: directory)
        try removeItem(directory)
        return saved
    }

    // MARK: - Details

    private func directory(of id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
    }

    /// The folder of a record, after making sure that `id` cannot lead anywhere else.
    private func checkedDirectory(of id: String) throws -> URL {
        guard RecentID.date(of: id) != nil else { throw Failure.invalidID(id) }
        return directory(of: id)
    }

    /// The names of the records on disk, newest first. Things that are not records are not here:
    /// a name that is not the name of a record, or one that is a file rather than a folder.
    private func recordIDs() -> [String] {
        let entries =
            (try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return entries.filter { entry in
            RecentID.date(of: entry.lastPathComponent) != nil
                && (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }
        .map(\.lastPathComponent)
        .sorted(by: >)
    }

    /// What the files in a folder take, in bytes. Folders inside it are not counted: a record has
    /// none.
    private func bytes(in directory: URL) -> Int64 {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(Int64(0)) { total, file in
            total + Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    /// Deletes the records the retention rules give up, oldest first.
    ///
    /// - Returns: What is kept, newest first: all the records that were not given up, whether or
    ///   not deleting the others worked. And the names of the records that were deleted.
    private func applyRetention() -> (kept: [Found], deleted: [String]) {
        // The name was checked by `recordIDs`.
        let found = recordIDs().compactMap { id in
            RecentID.date(of: id).map {
                Found(id: id, capturedAt: $0, bytes: bytes(in: directory(of: id)))
            }
        }
        let doomed = retention().deletions(
            from: found.map {
                RecentRetention.Entry(id: $0.id, capturedAt: $0.capturedAt, bytes: $0.bytes)
            }, now: now())
        var deleted: [String] = []
        for id in doomed {
            do {
                try removeItem(directory(of: id))
                deleted.append(id)
            } catch {
                log.error(
                    "could not delete the record \(id, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        return (found.filter { !doomed.contains($0.id) }, deleted)
    }

    private func read(_ found: Found, decoding: Bool) -> (record: RecentRecord, picture: CGImage?) {
        do {
            let (details, picture) = try readDetails(
                in: directory(of: found.id), decoding: decoding)
            return (
                RecentRecord(id: found.id, capturedAt: found.capturedAt, details: details), picture
            )
        } catch {
            log.error(
                "the record \(found.id, privacy: .public) is damaged: \(String(describing: error), privacy: .public)"
            )
            return (RecentRecord(id: found.id, capturedAt: found.capturedAt, details: nil), nil)
        }
    }

    private func readDetails(
        in directory: URL, decoding: Bool
    ) throws -> (details: RecentRecord.Details, picture: CGImage?) {
        let manager = FileManager.default
        guard let metaData = try? Data(contentsOf: directory.appendingPathComponent(FileName.meta))
        else { throw Damage.noMeta }
        guard let meta = try? decoder.decode(Meta.self, from: metaData) else {
            throw Damage.unreadableMeta
        }
        // The original is only checked for being there: decoding it would take long, and what
        // the lists show is the thumbnail.
        guard manager.fileExists(atPath: directory.appendingPathComponent(FileName.original).path)
        else { throw Damage.noOriginal }
        let thumbnail = directory.appendingPathComponent(FileName.thumbnail)
        var picture: CGImage?
        if decoding {
            guard let data = try? Data(contentsOf: thumbnail) else { throw Damage.noThumbnail }
            guard let decoded = RecentThumbnail.decode(data) else {
                throw Damage.unreadableThumbnail
            }
            picture = decoded
        } else {
            guard manager.fileExists(atPath: thumbnail.path) else { throw Damage.noThumbnail }
            guard RecentThumbnail.hasImage(at: thumbnail) else { throw Damage.unreadableThumbnail }
        }
        return (
            RecentRecord.Details(
                pixelWidth: meta.pixelWidth, pixelHeight: meta.pixelHeight, scale: meta.scale),
            picture
        )
    }

    private func savedFile(in directory: URL) -> URL? {
        guard
            let data = try? Data(contentsOf: directory.appendingPathComponent(FileName.savedFile)),
            let note = try? JSONDecoder().decode(SavedFileNote.self, from: data)
        else { return nil }
        return URL(fileURLWithPath: note.path)
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

    private func encode<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(value)
    }
}

extension RecentStore {
    /// The store the app uses: the `Recents` folder in the app's own folder of Application
    /// Support, which the system names after the bundle identifier. The days it keeps the records
    /// are the ones the user chose in Settings, read when the rules apply (`savedRetention`).
    static let live = RecentStore(
        root: root(
            inApplicationSupport: FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask
            ).first ?? FileManager.default.temporaryDirectory,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.hanaasagi.snapflare"),
        retention: { savedRetention() })

    /// The rules for the days the user chose in Settings, which are in `defaults`: a week when
    /// none are, and the gigabyte as ever. Read each time, so that a change of the setting is
    /// in effect at the next pruning. `UserDefaults` may be used from any thread.
    static func savedRetention(in defaults: UserDefaults = .standard) -> RecentRetention {
        .keeping(days: AppPreferences.recentRetentionDays(in: defaults))
    }

    /// Where the records go for a given Application Support folder.
    static func root(inApplicationSupport folder: URL, bundleIdentifier: String) -> URL {
        folder.appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Recents", isDirectory: true)
    }
}
