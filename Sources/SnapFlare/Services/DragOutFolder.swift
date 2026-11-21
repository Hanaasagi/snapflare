import Foundation

/// A private place in the system temporary directory for the files a drag out hands over as
/// real files. See F-004 and ADR-013.
///
/// Each export gets a sub-folder of its own, so two files with the same name never collide and a
/// receiver that moves or renames its file leaves nothing of ours in the way. Nothing here is
/// precious: the folder is cleaned inside, before each export, and emptied when the app starts.
/// It only ever deletes what is below `root`.
struct DragOutFolder: Sendable {
    /// The folder that holds one sub-folder per exported file. Only ever cleaned inside.
    let root: URL
    /// How old a sub-folder may get before the next export removes it, in seconds.
    let maxAge: TimeInterval

    /// The app's own folder. Its name carries the bundle identifier, so it is ours alone.
    static let live = DragOutFolder(
        root: FileManager.default.temporaryDirectory
            .appendingPathComponent("io.github.hanaasagi.snapflare.drag-out", isDirectory: true),
        maxAge: 60 * 60)

    /// Writes `data` to a file called `fileName` in a new sub-folder of the root, after removing
    /// the sub-folders that are older than `maxAge`. Throws when the file cannot be written,
    /// and then leaves nothing behind.
    ///
    /// - Parameters:
    ///   - data: The bytes of the file.
    ///   - fileName: The name of the file, as the receiver will see it.
    ///   - write: How the bytes get to the file. The default writes them; tests replace it to
    ///     fail on demand.
    /// - Returns: The file.
    @discardableResult
    func export(
        _ data: Data, named fileName: String,
        write: (Data, URL) throws -> Void = { try $0.write(to: $1) }
    ) throws -> URL {
        removeOldFolders()
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(fileName)
        do {
            try write(data, file)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return file
    }

    /// Removes the root and everything in it. Fine when there is nothing to remove.
    func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    /// Removes the sub-folders created more than `maxAge` ago. Whatever cannot be read or
    /// removed stays: it is cleaned by a later export or by the next launch.
    private func removeOldFolders() {
        let oldest = Date().addingTimeInterval(-maxAge)
        let entries =
            (try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for entry in entries {
            let created = try? entry.resourceValues(forKeys: [.creationDateKey]).creationDate
            if let created, created < oldest {
                try? FileManager.default.removeItem(at: entry)
            }
        }
    }
}
