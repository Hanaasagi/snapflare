import CoreGraphics
import Foundation

/// Synthetic records and pictures for the previews of the drawer. Nothing here comes from the
/// screen or the disk.
enum PreviewDrawer {
    /// Pictures of four shapes, as small as the drawer's thumbnails are: 448 pixels on the longer
    /// side. They are wider than a tile, as wide as it, and one is taller, so the previews show
    /// how a picture is cropped to the tile.
    static let pictures: [CGImage] = [
        PreviewShots.desktop(width: 448, height: 291).image,
        PreviewShots.desktop(width: 448, height: 252).image,
        PreviewShots.desktop(width: 448, height: 125).image,
        PreviewShots.desktop(width: 291, height: 448).image,
    ]

    /// A screenshot taken `secondsAgo` before now.
    static func record(secondsAgo: TimeInterval, damaged: Bool = false) -> RecentRecord {
        let capturedAt = Date() - secondsAgo
        return RecentRecord(
            id: RecentID.make(capturedAt: capturedAt, random: { UInt32(secondsAgo) }),
            capturedAt: capturedAt,
            details: damaged
                ? nil : RecentRecord.Details(pixelWidth: 3024, pixelHeight: 1964, scale: 2))
    }

    /// `count` records, newest first: the first `firstAge` seconds old, and each older than the
    /// one before by `spacing` seconds. The indexes in `damaged` count from the newest.
    static func records(
        count: Int, firstAge: TimeInterval = 20, spacing: TimeInterval = 540,
        damaged: Set<Int> = []
    ) -> [RecentRecord] {
        (0..<count).map {
            record(secondsAgo: firstAge + TimeInterval($0) * spacing, damaged: damaged.contains($0))
        }
    }

    /// The picture of a record: one of `pictures`, which one depending on the record.
    static func picture(for id: String) -> CGImage {
        let sum = id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xffff }
        return pictures[sum % pictures.count]
    }
}
