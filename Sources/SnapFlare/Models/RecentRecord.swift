import CoreGraphics
import Foundation

/// One recent screenshot as the lists know it before any picture is loaded: when it was taken and
/// how large it is. See F-010 and F-013.
///
/// Hundreds of these can be in memory at once, so a record holds no image. The popover's
/// `RecentItem` is a record with its thumbnail decoded; the drawer asks `RecentThumbnails` for the
/// pictures it draws.
struct RecentRecord: Identifiable, Sendable, Equatable {
    /// What a readable record knows about its screenshot.
    struct Details: Sendable, Equatable {
        /// The size of the original image in pixels.
        let pixelWidth: Int
        let pixelHeight: Int
        /// The backing scale factor of the screen the screenshot was taken on.
        let scale: Double
    }

    /// The name of the record, which also puts it in order: newer names sort after older ones.
    let id: String
    /// When the screenshot was taken, as the name of the record says.
    let capturedAt: Date
    /// Nil when the record is damaged: its place is kept, but the only thing left to do with it is
    /// deleting it.
    let details: Details?

    var isDamaged: Bool { details == nil }
}

extension RecentRecord {
    /// The record of an item, without its picture.
    init(_ item: RecentItem) {
        self.init(
            id: item.id, capturedAt: item.capturedAt,
            details: item.details.map {
                Details(pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, scale: $0.scale)
            })
    }

    /// The record as the popover shows it, with its decoded thumbnail. A damaged record needs no
    /// picture. Nil when the record is readable and `thumbnail` is nil: the picture is not decoded
    /// yet, and there is nothing to show before it is.
    func item(thumbnail: CGImage?) -> RecentItem? {
        guard let details else { return RecentItem(id: id, capturedAt: capturedAt, details: nil) }
        guard let thumbnail else { return nil }
        return RecentItem(
            id: id, capturedAt: capturedAt,
            details: RecentItem.Details(
                pixelWidth: details.pixelWidth, pixelHeight: details.pixelHeight,
                scale: details.scale, thumbnail: thumbnail))
    }
}
