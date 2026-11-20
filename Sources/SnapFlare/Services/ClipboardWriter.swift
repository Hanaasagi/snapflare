import AppKit

/// Puts a screenshot on the pasteboard without making the caller wait for image encoding.
///
/// The pasteboard receives a promise instead of encoded bytes, so `write` returns within a few
/// milliseconds. PNG, and TIFF for screenshots below the pixel limit, are encoded on background
/// threads from that moment on. When another app pastes, the promise is fulfilled with the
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
    func write(_ shot: Shot) throws {
        let provider = EncodedImageProvider(
            image: shot.image, pointSize: shot.pointSize,
            includesTIFF: shot.pixelCount < tiffPixelLimit)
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

/// The result of a background job that any thread can wait for.
private final class PendingData: @unchecked Sendable {
    private let finished = DispatchSemaphore(value: 0)
    private var data: Data?

    init(encode: @escaping @Sendable () -> Data?) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            data = encode()
            finished.signal()
        }
    }

    /// Blocks until the job has finished. Safe to call more than once.
    func wait() -> Data? {
        finished.wait()
        finished.signal()
        return data
    }
}

/// Fulfils the pasteboard promise with bytes that were encoded in the background.
private final class EncodedImageProvider: NSObject, NSPasteboardItemDataProvider,
    @unchecked Sendable
{
    let types: [NSPasteboard.PasteboardType]
    private let png: PendingData
    private let tiff: PendingData?

    init(image: CGImage, pointSize: CGSize, includesTIFF: Bool) {
        types = includesTIFF ? [.png, .tiff] : [.png]
        png = PendingData {
            Self.bitmap(of: image, pointSize: pointSize).representation(
                using: .png, properties: [:])
        }
        tiff =
            includesTIFF
            ? PendingData { Self.bitmap(of: image, pointSize: pointSize).tiffRepresentation } : nil
        super.init()
    }

    /// The pixels as a bitmap that also knows how large it is on screen. The encoders write that
    /// size as pixels per inch (144 for a 2x display, like a system screenshot), which keeps other
    /// apps from pasting a Retina screenshot at twice its size.
    private static func bitmap(of image: CGImage, pointSize: CGSize) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(cgImage: image)
        bitmap.size = pointSize
        return bitmap
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        let pending = type == .tiff ? tiff : png
        if let data = pending?.wait() {
            item.setData(data, forType: type)
        }
    }
}
