import AppKit

/// Turns a screenshot into a PNG file, and never replaces a file that is already there.
enum ScreenshotFileWriter {
    enum Failure: Error, Equatable {
        case encodingFailed
        /// Every candidate name in the folder was already taken.
        case noFreeName
    }

    /// PNG bytes with the pixels exactly as captured and the color profile embedded. The size on
    /// screen is stored as the resolution (144 pixels per inch for a 2x display, like a system
    /// screenshot), so viewers show a Retina screenshot at the size it had on screen.
    static func pngData(for shot: Shot) throws -> Data {
        let bitmap = NSBitmapImageRep(cgImage: shot.image)
        bitmap.size = shot.pointSize
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw Failure.encodingFailed
        }
        return data
    }

    /// Writes `data` as `<name>.png` in `folder`, or as `<name> 2.png`, `<name> 3.png` and so on
    /// when that name is taken, and returns the file it created.
    ///
    /// Each attempt creates the file exclusively, so an existing file is never replaced, even when
    /// somebody else takes the name a moment after it was free. Measured on APFS, HFS+, exFAT and
    /// FAT32: of several simultaneous writers exactly one gets the name. Moving a temporary file
    /// into place would be atomic, but `FileManager.moveItem` replaces silently under a race and
    /// exclusive renaming is not supported on exFAT. So the write is not atomic: a crash or quit
    /// during the few milliseconds of writing can leave a truncated file. A write that fails
    /// halfway, for example on a full disk, is cleaned up.
    ///
    /// - Parameter create: Makes the file. Tests replace it to fail after the file exists.
    static func write(
        _ data: Data, named name: String, in folder: URL, attempts: Int = 1000,
        create: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .withoutOverwriting) }
    ) throws -> URL {
        for number in stride(from: 1, through: attempts, by: 1) {
            let candidate = number == 1 ? name : "\(name) \(number)"
            let url = folder.appendingPathComponent(candidate).appendingPathExtension("png")
            do {
                try create(data, url)
                return url
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            } catch {
                // Foundation leaves behind what it had written when it fails, for example when
                // the disk fills up. A name that was taken before would have been reported as
                // "file exists" above, so whatever is at this path now was made by this attempt.
                try? FileManager.default.removeItem(at: url)
                throw error
            }
        }
        throw Failure.noFreeName
    }
}
