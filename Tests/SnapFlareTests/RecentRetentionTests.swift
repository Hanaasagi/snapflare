import Foundation
import Testing

@testable import SnapFlare

@Suite("RecentRetention")
struct RecentRetentionTests {
    private let day: TimeInterval = 24 * 60 * 60
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let rules = RecentRetention(maxAge: 7 * 24 * 60 * 60, maxBytes: 100)

    /// A record taken `age` seconds before `now`. Its name carries the capture time, as the name
    /// of a real record does, so names put the entries in order of time.
    private func entry(age: TimeInterval, bytes: Int64 = 1) -> RecentRetention.Entry {
        let capturedAt = now - age
        return RecentRetention.Entry(
            id: RecentID.make(capturedAt: capturedAt, random: { 0 }), capturedAt: capturedAt,
            bytes: bytes)
    }

    // MARK: - What the product keeps

    @Test("the product keeps a week, and a gigabyte of a thousand million bytes")
    func standardRules() {
        #expect(RecentRetention.standard.maxAge == 7 * 24 * 60 * 60)
        #expect(RecentRetention.standard.maxBytes == 1_000_000_000)
    }

    // MARK: - Age

    @Test("records that are young and small are all kept")
    func youngRecordsAreKept() {
        let entries = [entry(age: 10), entry(age: day), entry(age: 6 * day)]

        #expect(rules.deletions(from: entries, now: now).isEmpty)
    }

    @Test("a record is expired when it is exactly as old as the limit, not a moment before")
    func expiryStartsAtTheLimit() {
        let justYoung = entry(age: 7 * day - 1)
        let justOld = entry(age: 7 * day)
        let older = entry(age: 7 * day + 1)

        let deleted = rules.deletions(from: [justYoung, justOld, older], now: now)

        #expect(deleted == [older.id, justOld.id])
        #expect(rules.isExpired(capturedAt: justYoung.capturedAt, now: now) == false)
        #expect(rules.isExpired(capturedAt: justOld.capturedAt, now: now) == true)
    }

    @Test("a record taken after now, because the clock was set back, is kept however far ahead")
    func recordsFromTheFutureAreKept() {
        let entries = [entry(age: -1), entry(age: -400 * day), entry(age: 1)]

        #expect(rules.deletions(from: entries, now: now).isEmpty)
        #expect(rules.isExpired(capturedAt: now + 400 * day, now: now) == false)
    }

    @Test("expiry deletes the newest record too when it is the one that is old")
    func expiryDoesNotSpareTheNewest() {
        let only = entry(age: 8 * day)

        #expect(rules.deletions(from: [only], now: now) == [only.id])
    }

    // MARK: - Size

    @Test("the oldest records go first, as many as it takes to fit")
    func oldestGoFirstUntilItFits() {
        // 160 bytes against a limit of 100: the two oldest must go, then 80 is left.
        let newest = entry(age: 10, bytes: 40)
        let second = entry(age: 20, bytes: 40)
        let third = entry(age: 30, bytes: 40)
        let oldest = entry(age: 40, bytes: 40)

        let deleted = rules.deletions(from: [newest, second, third, oldest], now: now)

        #expect(deleted == [oldest.id, third.id])
    }

    @Test("a total exactly at the limit is kept; one byte over costs the oldest record")
    func limitIsInclusive() {
        let newer = entry(age: 10, bytes: 50)
        let older = entry(age: 20, bytes: 50)
        let oldest = entry(age: 30, bytes: 1)

        #expect(rules.deletions(from: [newer, older], now: now).isEmpty)
        #expect(rules.deletions(from: [newer, older, oldest], now: now) == [oldest.id])
    }

    @Test("what goes is the oldest, not the biggest")
    func ageDecidesNotSize() {
        let newest = entry(age: 10, bytes: 90)
        let small = entry(age: 20, bytes: 5)
        let oldest = entry(age: 30, bytes: 10)

        // 105 bytes: dropping the oldest, which is not the biggest, is enough.
        #expect(rules.deletions(from: [newest, small, oldest], now: now) == [oldest.id])
    }

    @Test("records that are expired do not count against the size limit")
    func expiredRecordsTakeNoRoom() {
        let young = entry(age: 10, bytes: 60)
        let alsoYoung = entry(age: 20, bytes: 40)
        let expired = entry(age: 9 * day, bytes: 5_000)

        // Without the expired one the rest is exactly 100 bytes, so nothing else has to go.
        #expect(rules.deletions(from: [young, alsoYoung, expired], now: now) == [expired.id])
    }

    // MARK: - Both, in order

    @Test("the result is oldest first, whatever the order of the entries that were given")
    func resultIsOldestFirst() {
        let newest = entry(age: 10, bytes: 70)
        let middle = entry(age: 20, bytes: 70)
        let old = entry(age: 30, bytes: 70)
        let expired = entry(age: 8 * day, bytes: 70)
        let longExpired = entry(age: 20 * day, bytes: 70)

        let expected = [longExpired.id, expired.id, old.id, middle.id]
        let orders = [
            [newest, middle, old, expired, longExpired],
            [longExpired, expired, old, middle, newest],
            [old, newest, longExpired, middle, expired],
        ]
        for entries in orders {
            #expect(rules.deletions(from: entries, now: now) == expected)
        }
    }

    @Test("nothing to delete when there are no records")
    func noRecords() {
        #expect(rules.deletions(from: [], now: now).isEmpty)
    }
}
