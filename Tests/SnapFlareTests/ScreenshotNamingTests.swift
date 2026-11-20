import Foundation
import Testing

@testable import SnapFlare

/// The templates come from the compiled string catalog, so these tests also guard the exact
/// wording of the file name in each language.
@Suite("ScreenshotNaming")
struct ScreenshotNamingTests {
    /// A fixed offset without daylight saving, so results do not depend on this machine.
    private static let zone = TimeZone(secondsFromGMT: 8 * 3600)!

    /// A moment on the given day of November 2026, in `zone`.
    private static func date(
        day: Int = 20, hour: Int, minute: Int, second: Int, in zone: TimeZone = zone
    ) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = DateComponents(
            year: 2026, month: 11, day: day, hour: hour, minute: minute, second: second)
        return calendar.date(from: parts)!
    }

    private static func template(in language: String) throws -> String {
        let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        return bundle.localizedString(
            forKey: "file.screenshot.name", value: "<missing>", table: nil)
    }

    private static func name(
        _ language: String, at date: Date, in zone: TimeZone = zone
    ) throws -> String {
        ScreenshotNaming.baseName(for: date, template: try template(in: language), timeZone: zone)
    }

    @Test("Chinese names look like 截屏2026-11-20 10.21.55")
    func chineseName() throws {
        let name = try Self.name("zh-Hans", at: Self.date(hour: 10, minute: 21, second: 55))

        #expect(name == "截屏2026-11-20 10.21.55")
    }

    @Test("English names look like Screenshot 2026-11-20 at 10.21.55")
    func englishName() throws {
        let name = try Self.name("en", at: Self.date(hour: 10, minute: 21, second: 55))

        #expect(name == "Screenshot 2026-11-20 at 10.21.55")
    }

    @Test(
        "the time is on a 24-hour clock with two digits each, and has no colon or slash",
        arguments: [
            (10, 21, 55, "10.21.55"),
            (15, 4, 9, "15.04.09"),
            (9, 5, 7, "09.05.07"),
            (0, 5, 7, "00.05.07"),
        ])
    func twentyFourHourClock(hour: Int, minute: Int, second: Int, time: String) throws {
        let moment = Self.date(hour: hour, minute: minute, second: second)

        // No 12-hour clock and no AM or PM, in either language.
        #expect(try Self.name("en", at: moment) == "Screenshot 2026-11-20 at \(time)")
        #expect(try Self.name("zh-Hans", at: moment) == "截屏2026-11-20 \(time)")
        // A colon or a slash would not be welcome in a file name.
        #expect(!time.contains(":") && !time.contains("/"))
    }

    @Test("the time zone decides the date and the time")
    func timeZoneIsUsed() throws {
        let instant = Self.date(hour: 23, minute: 59, second: 58)
        let utc = try #require(TimeZone(identifier: "GMT"))

        let local = try Self.name("en", at: instant)
        let universal = try Self.name("en", at: instant, in: utc)

        #expect(local == "Screenshot 2026-11-20 at 23.59.58")
        #expect(universal == "Screenshot 2026-11-20 at 15.59.58")
    }

    @Test("the last days of the year keep the calendar year, not the week-numbering year")
    func calendarYear() throws {
        // 31 December 2026 belongs to week 1 of 2027, which a "YYYY" date format would print.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.zone
        let newYearsEve = try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: 31, hour: 22, minute: 5, second: 9)
            ))

        let name = try Self.name("en", at: newYearsEve)

        #expect(name == "Screenshot 2026-12-31 at 22.05.09")
    }

    @Test("a screenshot taken after midnight gets the next date")
    func midnightRollsTheDate() throws {
        let name = try Self.name("en", at: Self.date(day: 21, hour: 0, minute: 0, second: 1))

        #expect(name == "Screenshot 2026-11-21 at 00.00.01")
    }
}
