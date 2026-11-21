import Foundation

/// Synthetic recent screenshots for the previews. Nothing here comes from the screen or the disk.
enum PreviewRecents {
    /// A screenshot taken `secondsAgo` before now, with a made-up desktop as its picture.
    static func item(
        secondsAgo: TimeInterval, width: Int = 3024, height: Int = 1964, shot: Shot? = nil,
        damaged: Bool = false
    ) -> RecentItem {
        let capturedAt = Date() - secondsAgo
        let id = RecentID.make(capturedAt: capturedAt, random: { UInt32(secondsAgo) })
        guard !damaged else { return RecentItem(id: id, capturedAt: capturedAt, details: nil) }
        let picture = shot ?? PreviewShots.desktop(width: width, height: height)
        return RecentItem(
            id: id, capturedAt: capturedAt,
            details: RecentItem.Details(
                pixelWidth: picture.image.width, pixelHeight: picture.image.height, scale: 2,
                thumbnail: RecentThumbnail.make(from: picture.image)!))
    }

    /// The first `count` of five screenshots of different shapes and ages, newest first.
    static func items(_ count: Int) -> [RecentItem] {
        let shapes: [(seconds: TimeInterval, width: Int, height: Int)] = [
            (20, 3024, 1964), (150, 2560, 1440), (600, 1512, 982), (2 * 3600, 5120, 1440),
            (3 * 86400, 956, 1470),
        ]
        return shapes.prefix(count).map {
            item(secondsAgo: $0.seconds, width: $0.width, height: $0.height)
        }
    }
}
