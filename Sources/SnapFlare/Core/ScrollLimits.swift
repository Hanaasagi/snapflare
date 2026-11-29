/// How big a scrolling capture may get (F-101).
///
/// Two limits hold at the same time and the first one reached counts: the height of the picture
/// and its area. The area is what costs memory and encoding time, and a wide selection reaches it
/// long before it has as many rows as a narrow one.
enum ScrollLimits {
    /// The most rows the finished picture has, the bars at its top and bottom included.
    static let maximumRows = 30_000
    /// The most pixels the finished picture has: its width times its height.
    static let maximumPixels = 80_000_000

    /// The most rows a picture that is `width` pixels wide may have.
    static func maximumHeight(forWidth width: Int) -> Int {
        min(maximumRows, maximumPixels / max(width, 1))
    }

    /// Whether a picture of `height` rows is within a tenth of `maximum` rows, without being at
    /// the limit: the bar warns at that point, and says something else at the limit.
    static func isNear(height: Int, of maximum: Int) -> Bool {
        height < maximum && height * 10 >= maximum * 9
    }
}
