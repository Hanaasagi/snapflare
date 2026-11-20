import Foundation

/// File names for screenshots, in the style of the system's own: a localized prefix, the date and
/// the time, such as "截屏2026-11-20 10.21.55" or "Screenshot 2026-11-20 at 10.21.55".
enum ScreenshotNaming {
    /// The name without the file extension and without any suffix that makes it unique.
    ///
    /// Only the template follows the language. The date and the time are written the same way
    /// everywhere: `yyyy-MM-dd` and a 24-hour `HH.mm.ss`, in the Gregorian calendar with Western
    /// digits, whatever the region. A 12-hour clock is not supported on purpose.
    ///
    /// - Parameters:
    ///   - template: A format string that takes the date first and the time second (`%1$@` and
    ///     `%2$@`). It comes from the string catalog, so it follows the app's language.
    ///   - timeZone: The time zone the date and time are shown in.
    static func baseName(
        for date: Date,
        template: String,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        String(
            format: template,
            text(of: date, pattern: "yyyy-MM-dd", timeZone: timeZone),
            // Dots instead of colons: a colon is not welcome in a file name.
            text(of: date, pattern: "HH.mm.ss", timeZone: timeZone))
    }

    /// The POSIX locale and the Gregorian calendar keep the digits and the order of the fields
    /// the same whatever the user's region is.
    private static func text(of date: Date, pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
