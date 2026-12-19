import Foundation

/// Puts SnapFlare in the Applications folder, for a copy that was started from a place it should
/// not stay in: a disk image, or the temporary place macOS makes up for it (F-016).
///
/// The copy is made next to where it is to be, and is checked there. Only then does it take the
/// place of the copy that is there, in one step, so that whatever goes wrong, the copy that was
/// there is as it was and nothing is left behind. Administrator rights are never asked for: when
/// the folder cannot be written to, the user is told to drag the app in by hand.
struct AppInstaller {
    enum Failure: Error, Equatable {
        /// The Applications folder cannot be written to by this user.
        case notWritable
        /// The copy in Applications is of a later version than this one, which is not replaced by
        /// an older one.
        case newerInstalled(version: String)
        /// The files could not be copied. `reason` is what the system said.
        case copyFailed(reason: String)
        /// The copy did not pass the check of its code signature, so nothing was replaced.
        case signatureInvalid
    }

    /// Where the copy is to be: `/Applications/SnapFlare.app`.
    static let defaultDestination = URL(fileURLWithPath: "/Applications/SnapFlare.app")
    /// The longest the copy and the check of a copy may take, in seconds each.
    static let copyTimeout: TimeInterval = 120
    static let verifyTimeout: TimeInterval = 60

    let destination: URL
    let fileManager: FileManager

    init(destination: URL = AppInstaller.defaultDestination, fileManager: FileManager = .default) {
        self.destination = destination
        self.fileManager = fileManager
    }

    /// Copies the app at `source` to the destination and returns where it is.
    @discardableResult
    func install(_ source: URL) throws -> URL {
        let folder = destination.deletingLastPathComponent()
        guard fileManager.isWritableFile(atPath: folder.path) else { throw Failure.notWritable }

        if let installed = Self.version(ofAppAt: destination),
            let own = Self.version(ofAppAt: source), AppVersion.isNewer(installed, than: own)
        {
            throw Failure.newerInstalled(version: installed)
        }

        // A hidden name in the same folder: on the same volume the step that follows is a rename.
        let staged = folder.appendingPathComponent(
            ".\(destination.lastPathComponent).moving-\(UUID().uuidString)")
        // Gone already when the copy was moved into place, and then nothing happens.
        defer { try? fileManager.removeItem(at: staged) }

        try copy(source, to: staged)
        guard isSigned(staged) else { throw Failure.signatureInvalid }

        do {
            if fileManager.fileExists(atPath: destination.path) {
                _ = try fileManager.replaceItemAt(destination, withItemAt: staged)
            } else {
                try fileManager.moveItem(at: staged, to: destination)
            }
        } catch {
            throw Failure.copyFailed(reason: error.localizedDescription)
        }
        return destination
    }

    /// The `CFBundleShortVersionString` of the app at `app`, read from its `Info.plist` itself
    /// (`Bundle` keeps what it read for a path, and the app at a path can be replaced), or nil when
    /// there is no app, or it has no version.
    static func version(ofAppAt app: URL) -> String? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
            let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let info = object as? [String: Any]
        else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    /// Copies like `ditto` does, which keeps links, extended attributes and the signature.
    private func copy(_ source: URL, to staged: URL) throws {
        do {
            let output = try ExternalTool.run(
                "/usr/bin/ditto", [source.path, staged.path], timeout: Self.copyTimeout)
            guard output.status == 0 else {
                throw Failure.copyFailed(
                    reason: output.text.isEmpty ? "ditto exited with \(output.status)" : output.text
                )
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.copyFailed(reason: error.localizedDescription)
        }
    }

    /// Whether the signature of the app at `app` is whole, which is what `scripts/install.sh`
    /// asks of the copy it makes too. A check that cannot be run is a check that did not pass.
    private func isSigned(_ app: URL) -> Bool {
        let output = try? ExternalTool.run(
            "/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path],
            timeout: Self.verifyTimeout)
        return output?.status == 0
    }
}
