import Foundation

/// Saves a screenshot as a PNG file in the system screenshot folder.
///
/// It is a single closure so the capture flow can be tested with a stand-in that touches no files.
struct ScreenshotSaver: Sendable {
    /// Encodes the screenshot and writes the file. It does not return until the file is written,
    /// but it does the work off the calling thread, so the caller can simply wait for it.
    var save: @Sendable (Shot) async -> Result<URL, SaveFailure>
}

extension ScreenshotSaver {
    /// The real saver: the system screenshot folder and the app's language.
    static let live = ScreenshotSaver.make(
        location: .live,
        template: { String(localized: "file.screenshot.name", bundle: .snapflare) }
    )

    /// Builds a saver from its parts, so tests can decide the folder, the time and the wording.
    ///
    /// - Parameters:
    ///   - location: Where files go; asked again for every screenshot.
    ///   - template: The file name template, see `ScreenshotNaming`.
    ///   - now: The clock; the name carries the moment the saver was asked to save.
    static func make(
        location: ScreenshotLocation,
        template: @escaping @Sendable () -> String,
        now: @escaping @Sendable () -> Date = { Date() },
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> ScreenshotSaver {
        ScreenshotSaver { shot in
            let moment = now()
            // Encoding a large screenshot takes a while, so it is moved off the calling thread on
            // purpose. The low priority lets the clipboard's own encoding, which a paste may be
            // waiting for, go first.
            return await Task.detached(priority: .utility) {
                let folder = location.resolve()
                do {
                    let data = try ScreenshotFileWriter.pngData(for: shot)
                    let name = ScreenshotNaming.baseName(
                        for: moment, template: template(), locale: locale, timeZone: timeZone)
                    return .success(try ScreenshotFileWriter.write(data, named: name, in: folder))
                } catch {
                    return .failure(SaveFailure(folder: folder, underlying: error))
                }
            }.value
        }
    }
}
