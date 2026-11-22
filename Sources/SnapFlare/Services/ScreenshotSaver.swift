import Foundation

/// Saves a screenshot as a PNG file in the system screenshot folder.
///
/// It is a single closure so the capture flow can be tested with a stand-in that touches no files.
struct ScreenshotSaver: Sendable {
    /// Writes the encoded screenshot into a new file. It does not return until the file is
    /// written. It waits for the encoding if that is still running, and does all of its waiting
    /// and writing off the calling thread, so the caller can simply wait for it.
    var save: @Sendable (EncodedPNG) async -> Result<URL, SaveFailure>
}

extension ScreenshotSaver {
    /// The real saver: the system screenshot folder and the app's language.
    static let live = ScreenshotSaver.live(location: .live)

    /// The real saver around a given location, such as one that knows the folder the user chose
    /// in Settings.
    static func live(location: ScreenshotLocation) -> ScreenshotSaver {
        make(
            location: location,
            template: { String(localized: "file.screenshot.name", bundle: .snapflare) })
    }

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
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> ScreenshotSaver {
        ScreenshotSaver { png in
            let moment = now()
            // Waiting for a large screenshot to be encoded and then writing it take a while, so
            // both are moved off the calling thread on purpose. The encoding itself does not run
            // here: it runs at a higher priority, because a paste may be waiting for the same
            // bytes.
            return await Task.detached(priority: .utility) {
                let folder = location.resolve()
                do {
                    let data = try png.data()
                    let name = ScreenshotNaming.baseName(
                        for: moment, template: template(), timeZone: timeZone)
                    return .success(try ScreenshotFileWriter.write(data, named: name, in: folder))
                } catch {
                    return .failure(SaveFailure(folder: folder, underlying: error))
                }
            }.value
        }
    }
}
