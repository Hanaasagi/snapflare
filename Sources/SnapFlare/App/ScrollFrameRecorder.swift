#if DEBUG
    import AppKit
    import os

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "scroll")

    /// Saves the pictures of a scrolling capture into a folder, so that they can be put together
    /// again offline with other parameters (F-101, dev builds only).
    ///
    /// It is switched on by an environment variable that names the folder to save into; a capture
    /// gets a folder of its own inside it, named by the time it began, and the pictures in it are
    /// numbered in the order they were taken, the first one being the cut of the frozen picture.
    /// Nothing is saved without the variable.
    final class ScrollFrameRecorder: @unchecked Sendable {
        /// The environment variable that holds the folder.
        static let variable = "SNAPFLARE_SCROLL_FRAMES"

        /// The folder of this capture.
        let folder: URL

        private let queue = DispatchQueue(label: "io.github.hanaasagi.snapflare.scroll-frames")
        /// Touched on `queue` only.
        private var count = 0

        /// The recorder `environment` asks for, nil if it asks for none or the folder cannot be
        /// made.
        init?(
            environment: [String: String] = ProcessInfo.processInfo.environment,
            now: Date = Date()
        ) {
            guard let path = environment[Self.variable], !path.isEmpty else { return nil }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
            folder = URL(fileURLWithPath: path, isDirectory: true)
                .appendingPathComponent(formatter.string(from: now), isDirectory: true)
            do {
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true)
            } catch {
                log.error(
                    "the folder for the scroll pictures could not be made: \(error.localizedDescription, privacy: .public)"
                )
                return nil
            }
        }

        /// Saves `image` as the next picture, in the background.
        func record(_ image: CGImage) {
            queue.async { [self] in
                let file = folder.appendingPathComponent(
                    String(format: "frame-%04d.png", count))
                count += 1
                guard
                    let data = NSBitmapImageRep(cgImage: image).representation(
                        using: .png, properties: [:])
                else {
                    log.error("a scroll picture could not be encoded")
                    return
                }
                do {
                    try data.write(to: file)
                } catch {
                    log.error(
                        "a scroll picture could not be saved: \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }

        /// Returns when every picture given so far is written.
        func flush() {
            queue.sync {}
        }
    }
#endif
