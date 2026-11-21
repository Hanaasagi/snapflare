import Foundation

/// How long ago a recent screenshot was taken, in words. See F-010.
enum RecentTimeText {
    /// How often a popover that stays open recomputes the texts, in seconds.
    static let refreshInterval: TimeInterval = 30

    /// The last whole minute that is counted. Later than that, the date is shown.
    private static let lastCountedMinute = 10

    /// The text for a screenshot taken at `capturedAt`, seen at `now`:
    ///
    /// - under a minute: "Just now";
    /// - from the first to the tenth whole minute: "5 minutes ago", rounding down, so 10 minutes
    ///   and 59 seconds is still "10 minutes ago";
    /// - later: the system's relative date format, such as "Yesterday at 6:20 PM" or, for older
    ///   ones, the date and the time;
    /// - a screenshot from the future, which a clock that was turned back can cause: "Just now".
    ///
    /// The date format asks the system for the day words ("Today", "Yesterday"), and the system
    /// answers for the real current day. That is `now` in the app; tests compare with the same
    /// format instead of fixed text.
    static func text(
        for capturedAt: Date,
        now: Date,
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        // Truncating toward zero is rounding down for a screenshot from the past. One from the
        // future gives zero or less, which is below the first minute as well.
        let minutes = Int(now.timeIntervalSince(capturedAt) / 60)
        if minutes < 1 {
            return RecentsText.justNow(locale: locale)
        }
        if minutes <= lastCountedMinute {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.unitsStyle = .full
            formatter.dateTimeStyle = .numeric
            return formatter.localizedString(from: DateComponents(minute: -minutes))
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: capturedAt)
    }
}
