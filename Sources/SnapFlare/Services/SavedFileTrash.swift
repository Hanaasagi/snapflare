import Foundation

/// Moves the screenshot file that a record points to into the Trash. See F-010.
///
/// This is how deleting a recent screenshot also deletes the file the user sees. The app does not
/// compare the file with the screenshot first: whatever regular file is at the saved path is the
/// user's to delete, and the app only saves the trip to the Finder (product owner, 2026-11-21).
/// The only safety is the kind of thing at the path: a link or a folder is never moved.
struct SavedFileTrash: Sendable {
    /// Why nothing was moved. None of these is an error and none is shown to the user: a file
    /// that is not there was most likely moved away by the user.
    enum Skip: Equatable, Sendable {
        case missing
        case notARegularFile
    }

    enum Outcome: Sendable {
        case trashed
        case skipped(Skip)
        /// There was a file and the Trash did not take it.
        case failed(any Error)
    }

    /// Moves one file to the Trash. Tests replace it, so that they never touch the real Trash.
    var moveToTrash: @Sendable (URL) throws -> Void

    /// Moves the file to the user's Trash, where the Finder's "Put Back" finds it.
    static let live = SavedFileTrash {
        try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }

    /// Moves `file` to the Trash when it is a regular file. Blocks for as long as the move takes,
    /// so it does not belong on the main thread.
    func run(_ file: URL) -> Outcome {
        // `attributesOfItem` describes a link itself, not what it points to.
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        guard let type = attributes?[.type] as? FileAttributeType else {
            return .skipped(.missing)
        }
        guard type == .typeRegular else { return .skipped(.notARegularFile) }
        do {
            try moveToTrash(file)
            return .trashed
        } catch {
            return .failed(error)
        }
    }
}
