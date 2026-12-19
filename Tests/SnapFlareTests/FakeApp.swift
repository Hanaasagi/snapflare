import Darwin
import Foundation

@testable import SnapFlare

/// A small app with a whole ad-hoc signature, for the tests that copy apps around: the executable
/// of `/usr/bin/true`, an `Info.plist`, a file with a marker in it, a relative link and an extended
/// attribute, so that what a copy keeps can be seen. It is never started.
enum FakeApp {
    static let bundleIdentifier = "io.github.hanaasagi.snapflare.installtest"
    static let markerFile = "Contents/Resources/marker.txt"
    static let linkFile = "Contents/Resources/link"
    static let executable = "Contents/MacOS/SnapFlareTest"
    static let attributeName = "io.github.hanaasagi.snapflare.test"
    static let attributeValue = "kept"

    /// Makes the app at `url`, signed unless `signed` is false.
    static func make(
        at url: URL, version: String, marker: String = "made", signed: Bool = true
    ) throws {
        let fileManager = FileManager.default
        let macOS = url.appendingPathComponent("Contents/MacOS", isDirectory: true)
        let resources = url.appendingPathComponent("Contents/Resources", isDirectory: true)
        try fileManager.createDirectory(at: macOS, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: resources, withIntermediateDirectories: true)
        try fileManager.copyItem(
            at: URL(fileURLWithPath: "/usr/bin/true"),
            to: url.appendingPathComponent(executable))

        let info: [String: Any] = [
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleExecutable": "SnapFlareTest",
            "CFBundleName": "SnapFlare",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: url.appendingPathComponent("Contents/Info.plist"))

        let markerURL = url.appendingPathComponent(markerFile)
        try marker.write(to: markerURL, atomically: true, encoding: .utf8)
        try fileManager.createSymbolicLink(
            atPath: url.appendingPathComponent(linkFile).path, withDestinationPath: "marker.txt")
        let status = setxattr(
            markerURL.path, attributeName, attributeValue, attributeValue.utf8.count, 0, 0)
        precondition(status == 0, "the attribute could not be set")

        if signed {
            let output = try ExternalTool.run(
                "/usr/bin/codesign", ["--force", "--sign", "-", url.path], timeout: 60)
            precondition(output.status == 0, "codesign: \(output.text)")
        }
    }

    /// What the marker file of the app says, or nil when there is none.
    static func marker(of app: URL) -> String? {
        try? String(contentsOf: app.appendingPathComponent(markerFile), encoding: .utf8)
    }

    /// The extended attribute that `make` put on the marker file, or nil when it is not there.
    static func attribute(of app: URL) -> String? {
        let path = app.appendingPathComponent(markerFile).path
        var buffer = [UInt8](repeating: 0, count: 64)
        let size = getxattr(path, attributeName, &buffer, buffer.count, 0, 0)
        guard size >= 0 else { return nil }
        return String(decoding: buffer.prefix(size), as: UTF8.self)
    }

    /// Where the relative link of the app points, or nil when it is not a link.
    static func linkTarget(of app: URL) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(
            atPath: app.appendingPathComponent(linkFile).path)
    }

    /// Whether the signature of the app is whole, by the same check that the installer makes.
    static func isSigned(_ app: URL) -> Bool {
        let output = try? ExternalTool.run(
            "/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path], timeout: 60)
        return output?.status == 0
    }

    /// Changes the executable after it was signed, so that the signature is no longer whole.
    static func tamper(_ app: URL) throws {
        let handle = try FileHandle(forWritingTo: app.appendingPathComponent(executable))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("tampered".utf8))
    }
}
