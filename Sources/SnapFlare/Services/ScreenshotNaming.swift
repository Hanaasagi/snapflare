import Foundation

/// File names for screenshots, in the style of the system's own: a localized prefix, the date and
/// the time, such as "截屏2026-11-20 10.21.55" or "Screenshot 2026-11-20 at 10.21.55".
enum ScreenshotNaming {
    /// The name without the file extension and without any suffix that makes it unique.
    ///
    /// - Parameters:
    ///   - template: A format string that takes the date first and the time second (`%1$@` and
    ///     `%2$@`). It comes from the string catalog, so it follows the app's language.
    ///   - locale: Decides how the time is written, for example on a 12-hour or a 24-hour clock.
    ///   - timeZone: The time zone the date and time are shown in.
    static func baseName(
        for date: Date,
        template: String,
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        String(
            format: template,
            dateText(date, timeZone: timeZone),
            timeText(date, locale: locale, timeZone: timeZone))
    }

    /// Always `yyyy-MM-dd`, in the Gregorian calendar with Western digits, whatever the region.
    private static func dateText(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// The medium time style of the locale, with dots instead of colons because a colon is not
    /// welcome in a file name.
    private static func timeText(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .medium
        return formatter.string(from: date).replacingOccurrences(of: ":", with: ".")
    }
}
