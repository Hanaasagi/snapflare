import Foundation

@testable import SnapFlare

/// A new, empty folder in the system temporary directory. Tests that write files use one of these,
/// so they never touch the user's real folders.
struct TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapflare-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// The names of the files in the folder, sorted.
    func fileNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }

    /// Deletes the folder. Gives back write permission first, in case a test took it away.
    func remove() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        try? FileManager.default.removeItem(at: url)
    }
}

extension DragOutFolder {
    /// A drag-out folder inside `parent`, so a test never touches the one the app really uses.
    static func test(in parent: TemporaryFolder, maxAge: TimeInterval = 600) -> DragOutFolder {
        DragOutFolder(
            root: parent.url.appendingPathComponent("drag-out", isDirectory: true), maxAge: maxAge)
    }

    /// A folder at a path nobody has created. For tests that carry a promise around without ever
    /// putting it on a pasteboard, which is what writes into the folder.
    static func unused() -> DragOutFolder {
        DragOutFolder(
            root: FileManager.default.temporaryDirectory
                .appendingPathComponent("snapflare-tests-\(UUID().uuidString)", isDirectory: true),
            maxAge: 600)
    }

    /// Every regular file below the folder, however deep. Empty when the folder does not exist.
    func exportedFiles() -> [URL] {
        guard
            let walker = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isRegularFileKey])
        else { return [] }
        return walker.compactMap { $0 as? URL }.filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }
}
