import Foundation

@testable import SnapFlare

/// Synthetic records for the tests of the drawer.
enum DrawerFixtures {
    /// A record taken `seconds` after `RecentFixtures.moment`, readable or damaged.
    static func record(secondsAfter seconds: TimeInterval, damaged: Bool = false) -> RecentRecord {
        RecentRecord(
            id: RecentFixtures.id(secondsAfter: seconds),
            capturedAt: RecentFixtures.moment + seconds,
            details: damaged
                ? nil : RecentRecord.Details(pixelWidth: 3024, pixelHeight: 1964, scale: 2))
    }

    /// `count` records, one second apart, the newest first as the drawer lists them. The indexes in
    /// `damaged` count from the newest.
    static func records(_ count: Int, damaged: Set<Int> = []) -> [RecentRecord] {
        (0..<count).map { index in
            record(secondsAfter: TimeInterval(count - 1 - index), damaged: damaged.contains(index))
        }
    }
}
