import Foundation
import Testing

@testable import SnapFlare

@Suite("RecentTimeText")
struct RecentTimeTextTests {
    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh_Hans_CN")
    private let utc = TimeZone(identifier: "UTC")!
    private let capturedAt = RecentFixtures.moment

    /// The text of a screenshot that is `seconds` old.
    private func text(
        afterSeconds seconds: TimeInterval, locale: Locale, timeZone: TimeZone? = nil
    ) -> String {
        RecentTimeText.text(
            for: capturedAt, now: capturedAt + seconds, locale: locale, timeZone: timeZone ?? utc)
    }

    /// What the system's relative date format gives for the screenshot: the text that is used
    /// from the eleventh minute on.
    private func systemDate(locale: Locale, timeZone: TimeZone? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone ?? utc
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: capturedAt)
    }

    @Test("the texts are refreshed every 30 seconds while the popover is open")
    func refreshInterval() {
        #expect(RecentTimeText.refreshInterval == 30)
    }

    @Test("under a minute it says just now", arguments: [0, 1, 30, 59, 59.9])
    func justNow(seconds: TimeInterval) {
        #expect(text(afterSeconds: seconds, locale: english) == "Just now")
        #expect(text(afterSeconds: seconds, locale: chinese) == "刚刚")
    }

    @Test(
        "from the first to the tenth minute it counts whole minutes, rounding down",
        arguments: [
            (60.0, 1), (61, 1), (119.9, 1), (120, 2), (330, 5), (599, 9), (600, 10), (659.9, 10),
        ])
    func minutes(seconds: TimeInterval, expected: Int) {
        let minutes = expected == 1 ? "1 minute ago" : "\(expected) minutes ago"
        #expect(text(afterSeconds: seconds, locale: english) == minutes)
        #expect(text(afterSeconds: seconds, locale: chinese) == "\(expected)分钟前")
    }

    @Test("from the eleventh minute on it uses the system's relative date format")
    func laterUsesTheSystemDate() {
        for locale in [english, chinese] {
            let expected = systemDate(locale: locale)
            let ages: [TimeInterval] = [660, 3600, 86400, 40 * 86400]
            for seconds in ages {
                #expect(text(afterSeconds: seconds, locale: locale) == expected, "\(seconds)")
            }
        }
        // And it is not the minute count any more.
        #expect(text(afterSeconds: 660, locale: english) != "11 minutes ago")
        #expect(!systemDate(locale: english).isEmpty)
    }

    @Test("a screenshot from long ago shows its date in the medium style, with the time")
    func longAgoShowsTheDate() {
        // 2020-01-15 12:00:00 UTC. Not today and not yesterday, so no day word replaces the date.
        let longAgo = Date(timeIntervalSince1970: 1_579_089_600)
        let text = RecentTimeText.text(
            for: longAgo, now: longAgo + 40 * 86400, locale: english, timeZone: utc)

        // The long style would spell the month out.
        #expect(text.contains("Jan 15, 2020"))
        #expect(text.contains("12:00"))
    }

    @Test("the time of day in the older texts follows the time zone")
    func timeZoneIsUsed() throws {
        let shanghai = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let inUTC = text(afterSeconds: 3600, locale: english, timeZone: utc)
        let inShanghai = text(afterSeconds: 3600, locale: english, timeZone: shanghai)
        #expect(inUTC != inShanghai)
        #expect(inShanghai == systemDate(locale: english, timeZone: shanghai))
    }

    @Test(
        "a clock that was turned back makes the screenshot just now, not a time in the future",
        arguments: [-1.0, -59, -60, -3600, -86400])
    func clockTurnedBack(seconds: TimeInterval) {
        #expect(text(afterSeconds: seconds, locale: english) == "Just now")
        #expect(text(afterSeconds: seconds, locale: chinese) == "刚刚")
    }
}
