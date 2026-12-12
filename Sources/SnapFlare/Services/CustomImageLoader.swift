import CoreGraphics
import Foundation

/// How a picture that the user chose from a file is read to be the background of a decoration
/// (F-005, M10.3, third round).
///
/// The file is decoded at no more than `maxPixel` pixels on the longer side, with the turn that
/// the file says it has (a photo of a phone is stored sideways and tells so): the picture is
/// drawn to cover a screenshot, so a larger one would only cost memory and the time of every
/// redraw. A smaller one is kept as it is. The result is in memory only; nothing is written.
enum CustomImageLoader {
    /// The longest side of the picture that is kept, in pixels: 4096, which covers a screenshot
    /// from a 5K display with its margin, and takes some 64 MB at most (a square one).
    static let maxPixel = 4096

    /// How a file is read in the editor: off the main thread, since decoding a large photograph
    /// takes some hundreds of milliseconds.
    static let live: CustomImageLoad = { url in
        await Task.detached(priority: .userInitiated) { decode(url) }.value
    }

    /// The picture in the file at `url`, or nil when it is not a picture ImageIO can read (a
    /// document, a format it has no decoder for, a damaged file, a file that is gone). It reads
    /// on the calling thread, so it must not be the main thread.
    nonisolated static func decode(_ url: URL) -> CGImage? {
        RecentThumbnails.decode(at: url, maxPixel: maxPixel)
    }
}

/// What reads the picture in a file: the real one in the app, a stand-in in a test. It is asked on
/// the main actor, like what the editor does with the answer, and says nil when there is no
/// picture to be had.
typealias CustomImageLoad = @MainActor (URL) async -> CGImage?
