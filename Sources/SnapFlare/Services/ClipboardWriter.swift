import AppKit

/// Puts a screenshot on the pasteboard without making the caller wait for image encoding.
///
/// The pasteboard receives a promise instead of encoded bytes, so `write` returns within a few
/// milliseconds. The PNG is encoded by `EncodedPNG`, which the capture flow shares with the
/// screenshot file; TIFF, for screenshots below the pixel limit, is encoded here on a background
/// thread from the moment of the write. When another app pastes, the promise is fulfilled with the
/// finished bytes; if encoding is still running, the pasteboard callback waits for it.
///
/// Trade-off: the bytes exist only inside this process until somebody pastes. A normal quit still
/// delivers them, but a crash or a forced quit loses a screenshot that has not been pasted yet.
@MainActor
final class ClipboardWriter {
    enum Failure: Error, Equatable {
        case writeFailed
    }

    private let pasteboard: NSPasteboard
    private let tiffPixelLimit: Int

    /// - Parameters:
    ///   - pasteboard: Where to write. Tests pass a private named pasteboard.
    ///   - tiffPixelLimit: TIFF is offered only for screenshots with fewer pixels than this; its
    ///     uncompressed bytes get huge. The default is the product limit of 24,000,000 pixels.
    init(pasteboard: NSPasteboard = .general, tiffPixelLimit: Int = 24_000_000) {
        self.pasteboard = pasteboard
        self.tiffPixelLimit = tiffPixelLimit
    }

    /// Replaces the pasteboard contents with `shot`.
    ///
    /// - Parameter png: The PNG of `shot`, usually still being encoded. The pasteboard serves
    ///   exactly these bytes and never encodes a PNG of its own.
    func write(_ shot: Shot, png: EncodedPNG) throws {
        try write(png: png, pixelCount: shot.pixelCount) { shot.bitmap().tiffRepresentation }
    }

    /// Replaces the pasteboard contents with an image that is known only as PNG bytes, such as a
    /// recent screenshot read back from disk.
    ///
    /// - Parameters:
    ///   - png: The PNG of the image. The pasteboard serves exactly these bytes.
    ///   - pixelCount: The number of pixels of the image. TIFF is offered only below the limit.
    ///   - tiff: Makes the TIFF bytes. Called once, on a background thread, from the moment of
    ///     the write, and only when TIFF is offered.
    func write(
        png: EncodedPNG, pixelCount: Int, tiff: @escaping @Sendable () -> Data?
    ) throws {
        let provider = EncodedImageProvider(
            png: png, tiff: pixelCount < tiffPixelLimit ? tiff : nil)
        let item = NSPasteboardItem()
        guard item.setDataProvider(provider, forTypes: provider.types) else {
            throw Failure.writeFailed
        }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else {
            throw Failure.writeFailed
        }
    }
}

/// Fulfils the pasteboard promise with bytes that were encoded in the background.
private final class EncodedImageProvider: NSObject, NSPasteboardItemDataProvider,
    @unchecked Sendable
{
    let types: [NSPasteboard.PasteboardType]
    private let png: EncodedPNG
    private let tiff: PendingData?

    /// - Parameter tiff: Makes the TIFF bytes, or nil when TIFF is not offered.
    init(png: EncodedPNG, tiff: (@Sendable () -> Data?)?) {
        types = tiff == nil ? [.png] : [.png, .tiff]
        self.png = png
        self.tiff = tiff.map { PendingData(encode: $0) }
        super.init()
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        let data = type == .tiff ? tiff?.wait() : try? png.data()
        if let data {
            item.setData(data, forType: type)
        }
    }
}
