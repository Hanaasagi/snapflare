import AppKit

/// The PNG bytes of one screenshot, encoded once and shared by everybody who needs them.
///
/// Encoding is the most expensive step of a screenshot, and the clipboard and the screenshot file
/// want the same bytes. So the capture flow makes one of these per screenshot and hands it to
/// both. Creating it starts the encoding on a background thread at once; `data()` waits for that
/// one result, from any thread and any number of times, instead of encoding again.
final class EncodedPNG: Sendable {
    enum Failure: Error, Equatable {
        case encodingFailed
    }

    private let pending: PendingData

    /// - Parameter encode: Produces the bytes, or nil when encoding fails. It runs once, on a
    ///   background thread. Tests pass a stand-in to count or to delay the work.
    init(encode: @escaping @Sendable () -> Data?) {
        pending = PendingData(encode: encode)
    }

    /// The pixels exactly as captured, with the color profile embedded and the size on screen
    /// stored as the resolution, so viewers show a Retina screenshot at the size it had on screen.
    convenience init(_ shot: Shot) {
        self.init { shot.bitmap().representation(using: .png, properties: [:]) }
    }

    /// Waits until the encoding has finished and returns the bytes.
    func data() throws -> Data {
        guard let data = pending.wait() else { throw Failure.encodingFailed }
        return data
    }
}

extension Shot {
    /// The pixels as a bitmap that also knows how large it is on screen. The encoders write that
    /// size as pixels per inch (144 for a 2x display, like a system screenshot), which keeps other
    /// apps from pasting a Retina screenshot at twice its size.
    func bitmap() -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(cgImage: image)
        bitmap.size = pointSize
        return bitmap
    }
}
