import CoreGraphics
import Foundation

/// One entry of the list of recent screenshots, as the popover shows it. See F-010.
struct RecentItem: Identifiable, Sendable {
    /// What a readable record knows about its screenshot.
    struct Details: Sendable {
        /// The size of the original image in pixels, which is what the list shows.
        let pixelWidth: Int
        let pixelHeight: Int
        /// The backing scale factor of the screen the screenshot was taken on.
        let scale: Double
        /// The small image the list draws, already decoded.
        let thumbnail: CGImage
    }

    /// The name of the record, which also puts it in order: newer names sort after older ones.
    let id: String
    /// When the screenshot was taken, as the name of the record says.
    let capturedAt: Date
    /// Nil when the record is damaged: its place in the list is kept, but the only thing left to
    /// do with it is deleting it.
    let details: Details?

    var isDamaged: Bool { details == nil }
}
