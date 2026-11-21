import Foundation
import Testing

@testable import SnapFlare

@Suite("RecentID")
struct RecentIDTests {
    /// 2026-11-21 09:31:05.042 UTC.
    private let moment: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let seconds = calendar.date(
            from: DateComponents(
                year: 2026, month: 11, day: 21, hour: 9, minute: 31, second: 5))!
        return seconds.addingTimeInterval(0.042)
    }()

    @Test("a name is the UTC capture time to the millisecond, a dash and eight hex digits")
    func nameFormat() {
        let name = RecentID.make(capturedAt: moment, random: { 0x9f3a_7c1e })
        #expect(name == "20261121T093105042-9f3a7c1e")
    }

    @Test("the random part is padded with zeros to eight digits")
    func randomPartIsPadded() {
        #expect(
            RecentID.make(capturedAt: moment, random: { 0x2a }) == "20261121T093105042-0000002a")
    }

    @Test("sorting names as text sorts them by time")
    func namesSortByTime() {
        // One millisecond, one second, one minute, one day and one year apart: every field of
        // the name carries over at least once.
        let offsets: [TimeInterval] = [0, 0.001, 0.958, 60, 86400, 365 * 86400]
        let names = offsets.map { RecentID.make(capturedAt: moment + $0, random: { 0 }) }
        #expect(names == names.sorted())
        #expect(Set(names).count == offsets.count)
    }

    @Test("two shots in the same millisecond get different names")
    func sameMillisecondIsTold() {
        var next: UInt32 = 0
        let first = RecentID.make(
            capturedAt: moment,
            random: {
                next += 1
                return next
            })
        let second = RecentID.make(
            capturedAt: moment,
            random: {
                next += 1
                return next
            })
        #expect(first != second)
        #expect(first.hasPrefix("20261121T093105042-"))
        #expect(second.hasPrefix("20261121T093105042-"))
    }

    @Test("the milliseconds are rounded, not cut off")
    func millisecondsAreRounded() {
        // 41.6 ms is closer to 42 than to 41.
        #expect(
            RecentID.make(capturedAt: moment - 0.0004, random: { 0 })
                == "20261121T093105042-00000000")
        // 999.6 ms is a whole second: the second carries over, and the milliseconds do not read 1000.
        #expect(
            RecentID.make(capturedAt: moment + 0.9576, random: { 0 })
                == "20261121T093106000-00000000")
    }

    @Test("the second is never rounded up: 5.7 seconds is 700 milliseconds of the 5th second")
    func secondsAreCutOff() {
        #expect(
            RecentID.make(capturedAt: moment + 0.658, random: { 0 })
                == "20261121T093105700-00000000")
        #expect(
            RecentID.make(capturedAt: moment + 0.9, random: { 0 })
                == "20261121T093105942-00000000")
    }

    @Test("the random part really varies from one name to the next")
    func defaultRandomPartVaries() {
        let names = Set((0..<50).map { _ in RecentID.make(capturedAt: moment) })
        #expect(names.count > 1)
    }

    @Test("the capture time can be read back from a name")
    func dateOfName() throws {
        let name = RecentID.make(capturedAt: moment)
        let date = try #require(RecentID.date(of: name))
        #expect(abs(date.timeIntervalSince(moment)) < 0.0005)
    }

    @Test(
        "text that is not the name of a record is rejected",
        arguments: [
            "",
            ".DS_Store",
            "original.png",
            "20261121T093105042",
            "20261121T093105042-",
            "20261121T093105042-9f3a7c1",
            "20261121T093105042-9f3a7c1e0",
            "20261121T093105042-9F3A7C1E",
            "20261121T093105042-9f3a7c1g",
            "20261121T09310504x-9f3a7c1e",
            "2026112lT093105042-9f3a7c1e",
            "20261121T093105042_9f3a7c1e",
            "20261121 093105042-9f3a7c1e",
            " 20261121T093105042-9f3a7c1e",
            "20261121T093105042-9f3a7c1e.tmp",
            "20261321T093105042-9f3a7c1e",
            "20261131T093105042-9f3a7c1e",
            "20261121T253105042-9f3a7c1e",
            "20261121T093160042-9f3a7c1e",
            "２０２６1121T093105042-9f3a7c1e",
        ])
    func rejectsWhatIsNotARecord(_ name: String) {
        #expect(RecentID.date(of: name) == nil)
    }
}
