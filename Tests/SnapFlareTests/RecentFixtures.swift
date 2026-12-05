import Foundation
import Testing
import os

@testable import SnapFlare

/// Synthetic records for the tests of the recent screenshots. Nothing here reads the user's
/// files or touches the real folder the app keeps its records in.
enum RecentFixtures {
    /// 2026-11-21 09:31:05 UTC.
    static let moment = Date(timeIntervalSince1970: 1_795_253_465)

    /// What time it is for the tests, unless they move it: an hour after `moment`, so every
    /// record the fixtures name is young. The real clock would make them all old: the records of
    /// the fixtures were taken at `moment`, which is in the past.
    static let now = moment + 3_600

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
    /// and does not decode it. `originalBytes` makes it that many bytes long, for the tests of the
    /// size limit.
    static func record(
        _ id: String, width: Int = 3024, height: Int = 1964, scale: Double = 2,
        originalBytes: Int? = nil
    ) -> RecentStore.NewRecord {
        RecentStore.NewRecord(
            id: id,
            original: originalBytes.map { Data(repeating: 0x41, count: $0) }
                ?? Data("the original of \(id)".utf8),
            thumbnail: thumbnailPNG,
            pixelWidth: width, pixelHeight: height, scale: scale)
    }

    /// What the files in a folder take, in bytes: the number the store counts for a record.
    static func bytes(in directory: URL) -> Int64 {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.reduce(Int64(0)) { total, name in
            let attributes = try? FileManager.default.attributesOfItem(
                atPath: directory.appendingPathComponent(name).path)
            return total + Int64((attributes?[.size] as? NSNumber)?.int64Value ?? 0)
        }
    }
}

/// A clock a test can move. The store reads the time from one of these, so a test decides how old
/// a record is.
final class TestClock: Sendable {
    private let current: OSAllocatedUnfairLock<Date>

    init(_ start: Date = RecentFixtures.now) {
        current = OSAllocatedUnfairLock(initialState: start)
    }

    var now: Date { current.withLock { $0 } }

    func advance(by seconds: TimeInterval) {
        current.withLock { $0 += seconds }
    }

    func move(to date: Date) {
        current.withLock { $0 = date }
    }
}

extension RecentStore {
    /// A store whose records live in a folder of `parent` that does not exist yet. Its clock
    /// stands still at `RecentFixtures.now`, unless the test gives it its own.
    static func test(
        in parent: TemporaryFolder, retention: RecentRetention = .standard,
        now: @escaping @Sendable () -> Date = { RecentFixtures.now },
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) -> RecentStore {
        test(
            root: parent.url.appendingPathComponent("Recents", isDirectory: true),
            retention: retention, now: now, removeItem: removeItem)
    }

    /// A store whose records live in `root`, with a clock of the test's.
    static func test(
        root: URL, retention: RecentRetention = .standard,
        now: @escaping @Sendable () -> Date = { RecentFixtures.now },
        removeItem: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.removeItem(at: $0)
        }
    ) -> RecentStore {
        RecentStore(root: root, retention: retention, now: now, removeItem: removeItem)
    }
}
