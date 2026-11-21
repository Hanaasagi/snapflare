import AppKit

/// What a drag out of the thumbnail carries: the promise of a PNG file, and next to it the file
/// itself.
///
/// The promise is for receivers that ask for a file when the drop is accepted: only then is the
/// PNG written to the place the receiver names, on a background queue, after waiting for the
/// encoding if it is still running (ADR-012).
///
/// The real file is for receivers that cannot take a promise, such as the upload box of a web
/// page or a chat app, and reads a file URL instead. It is written when the drag starts, to the
/// private drag-out folder, after waiting for the encoding if it is still running: the item
/// goes onto the pasteboard with the file already there, because data that is only promised to
/// the pasteboard could not be read by another process (ADR-013). If the file cannot be made,
/// the item carries the promise alone, with no file URL type at all. See F-004.
final class ScreenshotFilePromise: NSFilePromiseProvider {
    /// A provider holds its delegate weakly, so the promise keeps the delegate alive itself.
    private let source: Source

    /// - Parameters:
    ///   - png: The screenshot. Its bytes are written as they are, never encoded again.
    ///   - capturedAt: The moment of the screenshot, which is part of the file name.
    ///   - template: The file name template, see `ScreenshotNaming`.
    ///   - timeZone: The time zone the name's date and time are shown in.
    ///   - folder: Where the real file goes.
    ///   - onFailure: Called when a file cannot be produced, after the system has been told:
    ///     for every promised write that fails, on the promise's background queue; and once for
    ///     the real file, on the thread that puts the item on the pasteboard.
    init(
        png: EncodedPNG,
        capturedAt: Date,
        template: String,
        timeZone: TimeZone = .autoupdatingCurrent,
        folder: DragOutFolder,
        onFailure: @escaping @Sendable (Error) -> Void
    ) {
        let name = ScreenshotNaming.baseName(
            for: capturedAt, template: template, timeZone: timeZone)
        let source = Source(
            fileName: "\(name).png", png: png, folder: folder, onFailure: onFailure)
        self.source = source
        // `init()` is the designated initializer; `init(fileType:delegate:)` only calls it.
        super.init()
        fileType = NSPasteboard.PasteboardType.png.rawValue
        delegate = source
    }

    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        // The file is made here, when the types are asked for, not when its URL is: a type that
        // is offered but has no data is not skipped by a receiver, it reads an empty URL. So
        // only a file that exists gets its type.
        let types = super.writableTypes(for: pasteboard)
        return source.realFile() == nil ? types : types + [.fileURL]
    }

    override func writingOptions(
        forType type: NSPasteboard.PasteboardType, pasteboard: NSPasteboard
    ) -> NSPasteboard.WritingOptions {
        // Eager: the URL goes onto the pasteboard with the item (see above).
        type == .fileURL ? [] : super.writingOptions(forType: type, pasteboard: pasteboard)
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        guard type == .fileURL else { return super.pasteboardPropertyList(forType: type) }
        return source.realFile()?.absoluteString
    }
}

extension ScreenshotFilePromise {
    /// The delegate that answers the receiving app, and the owner of the real file.
    private final class Source: NSObject, NSFilePromiseProviderDelegate, @unchecked Sendable {
        private let fileName: String
        private let png: EncodedPNG
        private let folder: DragOutFolder
        private let onFailure: @Sendable (Error) -> Void
        /// Where AppKit calls back. Not the main queue: waiting for the encoding and writing the
        /// file must not block the app's interface.
        private let queue: OperationQueue = {
            let queue = OperationQueue()
            queue.qualityOfService = .userInitiated
            return queue
        }()

        private enum RealFile {
            case notMade
            /// The file, or nil when making it failed. Kept either way: the file is made once.
            case made(URL?)
        }

        /// Guards `realFile`. The first request does the work while the others wait for it.
        private let lock = NSLock()
        private var realFileOutcome = RealFile.notMade

        init(
            fileName: String, png: EncodedPNG, folder: DragOutFolder,
            onFailure: @escaping @Sendable (Error) -> Void
        ) {
            self.fileName = fileName
            self.png = png
            self.folder = folder
            self.onFailure = onFailure
        }

        /// The real file, written on the first call. Nil when it cannot be made, which is
        /// reported to `onFailure` that once, not again for later calls.
        func realFile() -> URL? {
            let (url, failure): (URL?, Error?) = lock.withLock {
                if case .made(let url) = realFileOutcome { return (url, nil) }
                do {
                    let url = try folder.export(try png.data(), named: fileName)
                    realFileOutcome = .made(url)
                    return (url, nil)
                } catch {
                    realFileOutcome = .made(nil)
                    return (nil, error)
                }
            }
            // Outside the lock: the owner's closure is not ours to call while holding it.
            if let failure { onFailure(failure) }
            return url
        }

        func filePromiseProvider(
            _ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String
        ) -> String {
            fileName
        }

        /// Runs on `queue`. The receiver names the place, so the file is written there as it is.
        func filePromiseProvider(
            _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
            completionHandler: @escaping @Sendable (Error?) -> Void
        ) {
            do {
                try png.data().write(to: url)
                completionHandler(nil)
            } catch {
                completionHandler(error)
                onFailure(error)
            }
        }

        func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
            queue
        }
    }
}
