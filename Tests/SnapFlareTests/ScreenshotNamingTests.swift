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
        _ language: String, locale: String, at date: Date, in zone: TimeZone = zone
    ) throws -> String {
        ScreenshotNaming.baseName(
            for: date, template: try template(in: language), locale: Locale(identifier: locale),
            timeZone: zone)
    }

    @Test("Chinese names look like 截屏2026-11-20 10.21.55")
    func chineseName() throws {
        let name = try Self.name(
            "zh-Hans", locale: "zh_CN", at: Self.date(hour: 10, minute: 21, second: 55))

        #expect(name == "截屏2026-11-20 10.21.55")
    }

    @Test("English names look like Screenshot 2026-11-20 at 10.21.55")
    func englishName() throws {
        let name = try Self.name(
            "en", locale: "en_GB", at: Self.date(hour: 10, minute: 21, second: 55))

        #expect(name == "Screenshot 2026-11-20 at 10.21.55")
    }

    @Test(
        "a 12-hour clock keeps AM and PM and never uses a colon",
        arguments: [
            (10, 21, 55, "10.21.55", "AM"),
            (15, 4, 9, "3.04.09", "PM"),
        ])
    func twelveHourClock(hour: Int, minute: Int, second: Int, time: String, period: String) throws {
        let name = try Self.name(
            "en", locale: "en_US", at: Self.date(hour: hour, minute: minute, second: second))

        #expect(name.hasPrefix("Screenshot 2026-11-20 at \(time)"))
        #expect(name.hasSuffix(period))
        #expect(!name.contains(":"))
    }

    @Test("the date is always year-month-day with Western digits, whatever the region")
    func dateIgnoresTheRegion() throws {
        for locale in ["th_TH", "ar_SA", "ja_JP@calendar=japanese", "fa_IR"] {
            let name = try Self.name(
                "en", locale: locale, at: Self.date(hour: 10, minute: 21, second: 55))

            #expect(name.hasPrefix("Screenshot 2026-11-20 at "), "locale \(locale): \(name)")
        }
    }

    @Test("names are safe as file names in many regions")
    func noColonsOrSlashes() throws {
        for locale in ["zh_CN", "en_US", "de_DE", "ja_JP", "ar_SA", "fr_FR", "ko_KR"] {
            let name = try Self.name(
                "en", locale: locale, at: Self.date(hour: 21, minute: 5, second: 7))

            #expect(!name.contains(":") && !name.contains("/"), "locale \(locale): \(name)")
        }
    }

    @Test("the time zone decides the date and the time")
    func timeZoneIsUsed() throws {
        let instant = Self.date(hour: 23, minute: 59, second: 58)
        let utc = try #require(TimeZone(identifier: "GMT"))

        let local = try Self.name("en", locale: "en_GB", at: instant)
        let universal = try Self.name("en", locale: "en_GB", at: instant, in: utc)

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

        let name = try Self.name("en", locale: "en_GB", at: newYearsEve)

        #expect(name == "Screenshot 2026-12-31 at 22.05.09")
    }

    @Test("a screenshot taken after midnight gets the next date")
    func midnightRollsTheDate() throws {
        let name = try Self.name(
            "en", locale: "en_GB", at: Self.date(day: 21, hour: 0, minute: 0, second: 1))

        #expect(name == "Screenshot 2026-11-21 at 00.00.01")
    }
}
