import AppKit

/// What a drag out of the thumbnail carries: the promise of a PNG file, not the file itself.
///
/// Starting a drag writes nothing and waits for nothing. When the drop is accepted, the receiving
/// app asks for the file, and only then is the PNG written to the place it names. That happens on
/// a background queue, after waiting for the encoding if it is still running. See F-004 and
/// ADR-012.
final class ScreenshotFilePromise: NSFilePromiseProvider {
    /// A provider holds its delegate weakly, so the promise keeps the delegate alive itself.
    private let source: Source

    /// - Parameters:
    ///   - png: The screenshot. Its bytes are written as they are, never encoded again.
    ///   - capturedAt: The moment of the screenshot, which is part of the file name.
    ///   - template: The file name template, see `ScreenshotNaming`.
    ///   - timeZone: The time zone the name's date and time are shown in.
    ///   - onFailure: Called once for every write that fails, after the system has been told.
    ///     It runs on the promise's background queue.
    init(
        png: EncodedPNG,
        capturedAt: Date,
        template: String,
        timeZone: TimeZone = .autoupdatingCurrent,
        onFailure: @escaping @Sendable (Error) -> Void
    ) {
        let name = ScreenshotNaming.baseName(
            for: capturedAt, template: template, timeZone: timeZone)
        let source = Source(fileName: "\(name).png", png: png, onFailure: onFailure)
        self.source = source
        // `init()` is the designated initializer; `init(fileType:delegate:)` only calls it.
        super.init()
        fileType = NSPasteboard.PasteboardType.png.rawValue
        delegate = source
    }
}

extension ScreenshotFilePromise {
    /// The delegate that answers the receiving app.
    private final class Source: NSObject, NSFilePromiseProviderDelegate, @unchecked Sendable {
        private let fileName: String
        private let png: EncodedPNG
        private let onFailure: @Sendable (Error) -> Void
        /// Where AppKit calls back. Not the main queue: waiting for the encoding and writing the
        /// file must not block the app's interface.
        private let queue: OperationQueue = {
            let queue = OperationQueue()
            queue.qualityOfService = .userInitiated
            return queue
        }()

        init(fileName: String, png: EncodedPNG, onFailure: @escaping @Sendable (Error) -> Void) {
            self.fileName = fileName
            self.png = png
            self.onFailure = onFailure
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
