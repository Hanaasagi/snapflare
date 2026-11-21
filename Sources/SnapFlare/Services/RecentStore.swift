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
/// Everything here is private data of the app, which it keeps tidy on its own: records beyond the
/// limit are deleted. The screenshot files the user sees are never touched by this type, only
/// remembered by path.
///
/// All disk work runs one task at a time inside the actor, so callers do the slow work (encoding,
/// making the thumbnail) before they call `add`.
actor RecentStore {
    /// How many records are kept. Fixed in M1.3.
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

    /// The folder that holds one folder per record.
    nonisolated let root: URL
    private let limit: Int
    private let removeItem: @Sendable (URL) throws -> Void
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "recents")

    /// - Parameters:
    ///   - root: The folder that holds the records. It does not have to exist yet.
    ///   - limit: How many records are kept. Tests change it; the app uses `RecentStore.limit`.
    ///   - removeItem: How a folder is deleted. Tests replace it to make deleting fail.
    init(
        root: URL,
        limit: Int = RecentStore.limit,
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) {
        self.root = root
        self.limit = limit
        self.removeItem = removeItem
    }

    /// Where the PNG of a record is, or would be. A plain path, so the caller can read it from
    /// anywhere without waiting for the store.
    nonisolated func originalURL(for id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(FileName.original)
    }

    // MARK: - Reading

    /// The records on disk, newest first. Records beyond the limit are deleted on the way,
    /// oldest first. A record that cannot be read is in the list as a damaged one.
    func load() -> [RecentItem] {
        let ids = recordIDs()
        for id in ids.dropFirst(limit) {
            do {
                try removeItem(directory(of: id))
            } catch {
                log.error(
                    "could not delete the surplus record \(id, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        return ids.prefix(limit).map { item(for: $0) }
    }

    // MARK: - Writing

    /// Writes a record, then deletes the records beyond the limit.
    ///
    /// If writing fails, the folder made for it is deleted again and the error is thrown. When
    /// the deleting fails as well, what is left is a damaged record, which the list shows as such.
    ///
    /// - Returns: The names of the records that were deleted because of the limit. They can
    ///   include the new one, when it is older than the five that are kept.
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
        return evictSurplus()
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

    private func evictSurplus() -> [String] {
        var evicted: [String] = []
        for id in recordIDs().dropFirst(limit) {
            do {
                try removeItem(directory(of: id))
                evicted.append(id)
            } catch {
                log.error(
                    "could not delete the surplus record \(id, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        return evicted
    }

    private func item(for id: String) -> RecentItem {
        // The name was checked by `recordIDs`.
        let capturedAt = RecentID.date(of: id) ?? Date(timeIntervalSince1970: 0)
        do {
            let details = try readDetails(in: directory(of: id))
            return RecentItem(id: id, capturedAt: capturedAt, details: details)
        } catch {
            log.error(
                "the record \(id, privacy: .public) is damaged: \(String(describing: error), privacy: .public)"
            )
            return RecentItem(id: id, capturedAt: capturedAt, details: nil)
        }
    }

    private func readDetails(in directory: URL) throws -> RecentItem.Details {
        let manager = FileManager.default
        guard let metaData = try? Data(contentsOf: directory.appendingPathComponent(FileName.meta))
        else { throw Damage.noMeta }
        guard let meta = try? decoder.decode(Meta.self, from: metaData) else {
            throw Damage.unreadableMeta
        }
        // The original is only checked for being there: decoding it would take long, and what
        // the list shows is the thumbnail.
        guard manager.fileExists(atPath: directory.appendingPathComponent(FileName.original).path)
        else { throw Damage.noOriginal }
        guard
            let thumbnailData = try? Data(
                contentsOf: directory.appendingPathComponent(FileName.thumbnail))
        else { throw Damage.noThumbnail }
        guard let thumbnail = RecentThumbnail.decode(thumbnailData) else {
            throw Damage.unreadableThumbnail
        }
        return RecentItem.Details(
            pixelWidth: meta.pixelWidth, pixelHeight: meta.pixelHeight, scale: meta.scale,
            thumbnail: thumbnail)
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
    /// Support, which the system names after the bundle identifier.
    static let live = RecentStore(
        root: root(
            inApplicationSupport: FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask
            ).first ?? FileManager.default.temporaryDirectory,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.hanaasagi.snapflare"))

    /// Where the records go for a given Application Support folder.
    static func root(inApplicationSupport folder: URL, bundleIdentifier: String) -> URL {
        folder.appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Recents", isDirectory: true)
    }
}
