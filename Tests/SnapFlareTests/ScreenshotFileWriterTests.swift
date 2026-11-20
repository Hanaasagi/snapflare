import AppKit
import ImageIO
import Testing
import os

@testable import SnapFlare

/// Every test writes into its own temporary folder; no real folder is touched.
@Suite("ScreenshotFileWriter")
struct ScreenshotFileWriterTests {
    @Test(
        "the PNG keeps the pixels and the color profile",
        arguments: [(name: "sRGB", displayP3: false), (name: "Display P3", displayP3: true)])
    func pngKeepsPixelsAndProfile(name: String, displayP3: Bool) throws {
        let source = TestImages.redBlue(width: 40, height: 20, displayP3: displayP3)

        let data = try ScreenshotFileWriter.pngData(for: Shot(image: source, scale: 2))

        let decoded = try TestPNG.decode(data)
        #expect(decoded.width == 40)
        #expect(decoded.height == 20)
        #expect(decoded.colorSpace?.name == source.colorSpace?.name)
        let left = TestPNG.samples(of: decoded, x: 5, y: 5)
        let right = TestPNG.samples(of: decoded, x: 35, y: 5)
        #expect(left == TestPNG.samples(of: source, x: 5, y: 5))
        #expect(right == TestPNG.samples(of: source, x: 35, y: 5))
        #expect(left != right)
    }

    @Test(
        "the PNG records the size on screen as its resolution",
        arguments: [(scale: 2.0, dpi: 144.0), (scale: 3.0, dpi: 216.0)])
    func recordsTheSizeOnScreen(scale: CGFloat, dpi: Double) throws {
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: scale)

        let properties = try TestPNG.properties(of: ScreenshotFileWriter.pngData(for: shot))

        #expect(properties[kCGImagePropertyDPIWidth] as? Double == dpi)
        #expect(properties[kCGImagePropertyDPIHeight] as? Double == dpi)
    }

    @Test("a 1x screenshot needs no resolution; viewers take 72 pixels per inch")
    func standardResolution() throws {
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1)

        let properties = try TestPNG.properties(of: ScreenshotFileWriter.pngData(for: shot))

        // The encoder leaves the resolution out when it is the default 72.
        let dpi = properties[kCGImagePropertyDPIWidth] as? Double
        #expect(dpi == nil || dpi == 72)
    }

    @Test("it writes <name>.png into the folder and nothing else")
    func writesTheFile() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        let url = try ScreenshotFileWriter.write(Data("png".utf8), named: "Shot", in: folder.url)

        #expect(url.path == folder.url.appendingPathComponent("Shot.png").path)
        #expect(try Data(contentsOf: url) == Data("png".utf8))
        #expect(try folder.fileNames() == ["Shot.png"])
    }

    @Test("a name that contains dots still gets .png appended")
    func dottedName() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        let url = try ScreenshotFileWriter.write(
            Data("png".utf8), named: "截屏2026-11-20 10.21.55", in: folder.url)

        #expect(url.lastPathComponent == "截屏2026-11-20 10.21.55.png")
    }

    @Test("a name that is taken is skipped, and the file that was there stays untouched")
    func existingFilesAreKept() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let original = folder.url.appendingPathComponent("Shot.png")
        try Data("keep me".utf8).write(to: original)

        let second = try ScreenshotFileWriter.write(Data("two".utf8), named: "Shot", in: folder.url)
        let third = try ScreenshotFileWriter.write(
            Data("three".utf8), named: "Shot", in: folder.url)

        #expect(second.lastPathComponent == "Shot 2.png")
        #expect(third.lastPathComponent == "Shot 3.png")
        #expect(try Data(contentsOf: original) == Data("keep me".utf8))
        // Skipping a name must not leave anything else behind.
        #expect(try folder.fileNames() == ["Shot 2.png", "Shot 3.png", "Shot.png"])
    }

    @Test("writers racing for the same name each end up with a file of their own")
    func racingWritersNeverOverwrite() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let count = 24
        let results = OSAllocatedUnfairLock<[Result<URL, any Error>]>(initialState: [])

        DispatchQueue.concurrentPerform(iterations: count) { index in
            let result = Result {
                try ScreenshotFileWriter.write(
                    Data("writer \(index)".utf8), named: "Shot", in: folder.url)
            }
            results.withLock { $0.append(result) }
        }

        let urls = try results.withLock { $0 }.map { try $0.get() }
        #expect(Set(urls.map(\.lastPathComponent)).count == count)
        let contents = try urls.map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
        #expect(Set(contents) == Set((0..<count).map { "writer \($0)" }))
        #expect(try folder.fileNames().count == count)
    }

    @Test("it gives up after the last candidate name instead of looping forever")
    func givesUp() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        for _ in 1...3 {
            _ = try ScreenshotFileWriter.write(Data("x".utf8), named: "Shot", in: folder.url)
        }

        #expect(throws: ScreenshotFileWriter.Failure.noFreeName) {
            try ScreenshotFileWriter.write(
                Data("x".utf8), named: "Shot", in: folder.url, attempts: 3)
        }
        #expect(try folder.fileNames().count == 3)
    }

    @Test("a write that fails halfway leaves no part of the file behind")
    func failedWriteIsCleanedUp() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        var thrown: (any Error)?

        do {
            // Like a full disk: the file exists, then the write fails.
            _ = try ScreenshotFileWriter.write(Data("x".utf8), named: "Shot", in: folder.url) {
                _, url in
                try Data("part".utf8).write(to: url)
                throw CocoaError(.fileWriteOutOfSpace)
            }
        } catch {
            thrown = error
        }

        #expect((thrown as? CocoaError)?.code == .fileWriteOutOfSpace)
        #expect(try folder.fileNames().isEmpty)
    }

    @Test("the next screenshot after a failed write gets the plain name again")
    func nameIsFreeAfterAFailedWrite() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        _ = try? ScreenshotFileWriter.write(Data("x".utf8), named: "Shot", in: folder.url) {
            _, url in
            try Data("part".utf8).write(to: url)
            throw CocoaError(.fileWriteOutOfSpace)
        }

        let url = try ScreenshotFileWriter.write(Data("ok".utf8), named: "Shot", in: folder.url)

        #expect(url.lastPathComponent == "Shot.png")
    }

    /// The error from writing one file, or nil when the write worked.
    private func failure(writingInto folder: URL) -> (any Error)? {
        do {
            _ = try ScreenshotFileWriter.write(Data("x".utf8), named: "Shot", in: folder)
            return nil
        } catch {
            return error
        }
    }

    @Test("a folder that does not exist is an error, and nothing gets created")
    func missingFolder() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let missing = folder.url.appendingPathComponent("missing", isDirectory: true)

        let error = failure(writingInto: missing)

        // The real cause comes through; it is not disguised as "every name is taken".
        #expect(error != nil)
        #expect(!(error is ScreenshotFileWriter.Failure))
        #expect(try folder.fileNames().isEmpty)
    }

    @Test("a folder without write permission is an error, and nothing gets created")
    func lockedFolder() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: folder.url.path)

        let error = failure(writingInto: folder.url)

        #expect(error != nil)
        #expect(!(error is ScreenshotFileWriter.Failure))
        #expect(try folder.fileNames().isEmpty)
    }
}
