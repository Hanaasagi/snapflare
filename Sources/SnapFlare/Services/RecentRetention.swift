import Foundation

/// How long the recent screenshots are kept and how much room they may take together: the rules by
/// which `RecentStore` deletes records on its own. See F-010 and F-013.
///
/// Nothing here touches the disk. The rules are told what is there and what time it is, and say
/// what to delete. Only the private copies of the app are ever at stake: a screenshot file the
/// user saved is not in the folder of a record, so it is neither counted nor deleted.
struct RecentRetention: Equatable, Sendable {
    /// What the rules need to know about one record.
    struct Entry: Equatable, Sendable {
        /// The name of the record. It carries the capture time, so names put the records in order.
        let id: String
        let capturedAt: Date
        /// What the folder of the record takes on disk, in bytes.
        let bytes: Int64
    }

    /// A record is expired once it is this old, in seconds.
    let maxAge: TimeInterval
    /// The most the folders of all records may take together, in bytes.
    let maxBytes: Int64

    /// What the product keeps: seven days, and a gigabyte of 10⁹ bytes in total (F-013).
    static let standard = RecentRetention(
        maxAge: TimeInterval(standardDays) * secondsPerDay, maxBytes: gigabyte)

    // MARK: - The setting

    /// The days the product keeps when the user has not chosen, and the fewest and the most the
    /// setting allows (F-010). A day at the least: fewer would delete a screenshot as it is taken.
    static let standardDays = 7
    static let allowedDays = 1...365

    private static let secondsPerDay: TimeInterval = 24 * 60 * 60
    private static let gigabyte: Int64 = 1_000_000_000

    /// `days` brought into `allowedDays`.
    static func clamped(days: Int) -> Int {
        min(max(days, allowedDays.lowerBound), allowedDays.upperBound)
    }

    /// The rules for a setting of `days`: that many days of age, and the same gigabyte of room.
    /// A number outside `allowedDays` is brought into it, so no setting makes a rule that deletes
    /// everything.
    static func keeping(days: Int) -> RecentRetention {
        RecentRetention(
            maxAge: TimeInterval(clamped(days: days)) * secondsPerDay, maxBytes: gigabyte)
    }

    /// How many of the records taken at `capturedAts` these rules expire at `now` and `other` does
    /// not: what changing from `other` to these rules deletes for being old. A record that was
    /// expired already counts for neither.
    func newlyExpired(among capturedAts: [Date], now: Date, comparedTo other: RecentRetention)
        -> Int
    {
        capturedAts.filter {
            isExpired(capturedAt: $0, now: now) && !other.isExpired(capturedAt: $0, now: now)
        }.count
    }

    // MARK: - Deleting

    /// Whether a record taken at `capturedAt` is expired at `now`. A record taken after `now`,
    /// which is what a clock that was set back leaves behind, is not: nothing is lost for it.
    func isExpired(capturedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(capturedAt) >= maxAge
    }

    /// The names of the records to delete at `now`, oldest first.
    ///
    /// The expired ones go first, even if one of them is the newest: age is absolute. Of the rest,
    /// the oldest go until what is left fits in `maxBytes`, and the newest one that is left stays
    /// whatever its size, so a screenshot that was just taken does not vanish.
    func deletions(from entries: [Entry], now: Date) -> [String] {
        let newestFirst = entries.sorted { $0.id > $1.id }
        let expired = newestFirst.filter { isExpired(capturedAt: $0.capturedAt, now: now) }
        var kept = newestFirst.filter { !isExpired(capturedAt: $0.capturedAt, now: now) }
        var total = kept.reduce(Int64(0)) { $0 + $1.bytes }
        var tooMuch: [Entry] = []
        while total > maxBytes, kept.count > 1, let oldest = kept.popLast() {
            total -= oldest.bytes
            tooMuch.append(oldest)
        }
        return (expired + tooMuch).map(\.id).sorted()
    }
}
