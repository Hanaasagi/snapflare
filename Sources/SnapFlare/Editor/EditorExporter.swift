import AppKit
import OSLog

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "editor")

/// Makes the picture the editor hands over, with the annotations on it, and puts it on the
/// pasteboard or into a file (F-005). The picture is always made from the original screenshot, in
/// its own pixels and color space, never from what the canvas shows.
///
/// Drawing, encoding and writing a large screenshot take a while, so they run off the main actor;
/// the caller only waits for them.
@MainActor
final class EditorExporter {
    enum Failure: Error, Equatable {
        /// The picture could not be made: there was no room for it.
        case renderFailed
    }

    private let clipboard: ClipboardWriter
    private let location: ScreenshotLocation
    private let template: @Sendable () -> String
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// - Parameters:
    ///   - clipboard: Where Copy writes. Tests pass one around a private pasteboard.
    ///   - location: Where the save panel starts: the folder the user chose in Settings, or the
    ///     system's, as for any other screenshot.
    ///   - template: The file name template, see `ScreenshotNaming`.
    init(
        clipboard: ClipboardWriter,
        location: ScreenshotLocation,
        template: @escaping @Sendable () -> String = {
            String(localized: "file.screenshot.name", bundle: .snapflare)
        },
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: TimeZone = .autoupdatingCurrent
    ) {
        self.clipboard = clipboard
        self.location = location
        self.template = template
        self.now = now
        self.timeZone = timeZone
    }

    // MARK: The save panel

    /// The name the save panel offers: the name of any screenshot of this moment, with `.png`.
    var suggestedFileName: String {
        ScreenshotNaming.baseName(for: now(), template: template(), timeZone: timeZone) + ".png"
    }

    /// The folder the save panel starts in.
    var suggestedFolder: URL {
        location.resolve()
    }

    // MARK: Copy and save

    /// Puts the screenshot, with the annotations on it, on the pasteboard; only the part of it
    /// that `crop` keeps, when there is one, and with `decoration` round it when there is one
    /// (M10.3). It returns when the pasteboard has it; the PNG is encoded after that, as for a
    /// screenshot (`ClipboardWriter`).
    func copy(
        _ shot: Shot, annotations: [Annotation], crop: CGRect? = nil,
        decoration: Decoration? = nil, watermark: WatermarkSettings? = nil
    ) async throws {
        #if DEBUG
            let clock = ContinuousClock()
            let start = clock.now
        #endif
        let rendered = try await Self.render(
            shot, annotations: annotations, crop: crop, decoration: decoration,
            watermark: watermark)
        #if DEBUG
            let drawn = clock.now
        #endif
        try clipboard.write(rendered, png: EncodedPNG(rendered))
        #if DEBUG
            log.info(
                """
                editor copy: \(rendered.image.width) × \(rendered.image.height) px, \
                \(annotations.count) annotations, \
                render \((drawn - start).milliseconds, format: .fixed(precision: 1)) ms, \
                clipboard \((clock.now - drawn).milliseconds, format: .fixed(precision: 1)) ms
                """)
        #endif
    }

    /// Writes the screenshot, with the annotations on it, as a PNG file at `url`, replacing a
    /// file that is there: the save panel has asked about that. Only the part of it that `crop`
    /// keeps, when there is one, and with `decoration` round it when there is one (M10.3). The
    /// file is written whole or not at all.
    ///
    /// - Throws: `SaveFailure` when the file cannot be written, `Failure.renderFailed` when the
    ///   picture cannot be made.
    func save(
        _ shot: Shot, annotations: [Annotation], crop: CGRect? = nil,
        decoration: Decoration? = nil, watermark: WatermarkSettings? = nil, to url: URL
    ) async throws {
        try await Task.detached(priority: .userInitiated) {
            #if DEBUG
                let clock = ContinuousClock()
                let start = clock.now
            #endif
            guard
                let rendered = Renderer.render(
                    shot, annotations: annotations, crop: crop, decoration: decoration,
                    watermark: watermark)
            else {
                throw Failure.renderFailed
            }
            #if DEBUG
                let drawn = clock.now
            #endif
            let data: Data
            do {
                data = try EncodedPNG(rendered).data()
            } catch {
                throw Failure.renderFailed
            }
            #if DEBUG
                let encoded = clock.now
            #endif
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                throw SaveFailure(folder: url.deletingLastPathComponent(), underlying: error)
            }
            #if DEBUG
                log.info(
                    """
                    editor save: \(rendered.image.width) × \(rendered.image.height) px, \
                    \(annotations.count) annotations, \
                    render \((drawn - start).milliseconds, format: .fixed(precision: 1)) ms, \
                    encode \((encoded - drawn).milliseconds, format: .fixed(precision: 1)) ms, \
                    write \((clock.now - encoded).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            #endif
        }.value
    }

    private static func render(
        _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
        watermark: WatermarkSettings?
    ) async throws -> Shot {
        let rendered = await Task.detached(priority: .userInitiated) {
            Renderer.render(
                shot, annotations: annotations, crop: crop, decoration: decoration,
                watermark: watermark)
        }.value
        guard let rendered else { throw Failure.renderFailed }
        return rendered
    }
}

#if DEBUG
    extension Duration {
        fileprivate var milliseconds: Double {
            Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        }
    }
#endif
