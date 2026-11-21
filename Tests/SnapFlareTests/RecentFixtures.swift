import Foundation
import Testing

@testable import SnapFlare

/// Synthetic records for the tests of the recent screenshots. Nothing here reads the user's
/// files or touches the real folder the app keeps its records in.
enum RecentFixtures {
    /// 2026-11-21 09:31:05 UTC.
    static let moment = Date(timeIntervalSince1970: 1_795_253_465)

    /// The name of a record taken `seconds` after `moment`. The random part is the number of
    /// whole seconds, so two names never collide unless a test wants them to.
    static func id(secondsAfter seconds: TimeInterval = 0, random: UInt32? = nil) -> String {
        RecentID.make(
            capturedAt: moment + seconds, random: { random ?? UInt32(max(0, seconds)) })
    }

    /// A small thumbnail as PNG bytes. Made once: the store only copies these bytes.
    static let thumbnailPNG: Data = {
        let image = TestImages.redBlue(width: 120, height: 76)
        return RecentThumbnail.encode(RecentThumbnail.make(from: image)!)!
    }()

    /// A record to add. The original is not a real image: the store keeps its bytes as they are
    /// and does not decode it.
    static func record(
        _ id: String, width: Int = 3024, height: Int = 1964, scale: Double = 2
    ) -> RecentStore.NewRecord {
        RecentStore.NewRecord(
            id: id, original: Data("the original of \(id)".utf8), thumbnail: thumbnailPNG,
            pixelWidth: width, pixelHeight: height, scale: scale)
    }
}

extension RecentStore {
    /// A store whose records live in a folder of `parent` that does not exist yet.
    static func test(
        in parent: TemporaryFolder, limit: Int = RecentStore.limit,
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) -> RecentStore {
        RecentStore(
            root: parent.url.appendingPathComponent("Recents", isDirectory: true),
            limit: limit, removeItem: removeItem)
    }
}
