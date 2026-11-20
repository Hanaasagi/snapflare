import AppKit
import Testing
import os

@testable import SnapFlare

/// Every test saves into its own temporary folder. The system screenshot settings and the real
/// Desktop are never consulted.
@Suite("ScreenshotSaver")
struct ScreenshotSaverTests {
    private static let english = "Screenshot %1$@ at %2$@"
    private static let moment = ISO8601DateFormatter().date(from: "2026-11-20T10:21:55Z")!

    private static func saver(
        in folder: URL, template: String = english, locale: String = "en_GB",
        spy: @escaping @Sendable () -> Void = {}
    ) -> ScreenshotSaver {
        .make(
            location: ScreenshotLocation(
                preference: { folder.path },
                desktop: { URL(fileURLWithPath: "/nonexistent/Desktop", isDirectory: true) },
                isFolder: { _ in true }
            ),
            template: {
                spy()
                return template
            },
            now: { moment },
            locale: Locale(identifier: locale),
            timeZone: TimeZone(identifier: "GMT")!
        )
    }

    private static let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 2)

    @Test("it saves a PNG into the chosen folder, named after the moment of the screenshot")
    func savesTheFile() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        let url = try await Self.saver(in: folder.url).save(Self.shot).get()

        #expect(url.lastPathComponent == "Screenshot 2026-11-20 at 10.21.55.png")
        #expect(try folder.fileNames() == ["Screenshot 2026-11-20 at 10.21.55.png"])
        let image = try TestPNG.decode(Data(contentsOf: url))
        #expect(image.width == 40)
        #expect(image.height == 20)
    }

    @Test("the name follows the language of the template")
    func chineseName() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let saver = Self.saver(in: folder.url, template: "截屏%1$@ %2$@", locale: "zh_CN")

        let url = try await saver.save(Self.shot).get()

        #expect(url.lastPathComponent == "截屏2026-11-20 10.21.55.png")
    }

    @Test("two screenshots in the same second both survive")
    func sameSecondTwice() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let saver = Self.saver(in: folder.url)

        _ = try await saver.save(Self.shot).get()
        _ = try await saver.save(Self.shot).get()

        #expect(
            try folder.fileNames() == [
                "Screenshot 2026-11-20 at 10.21.55 2.png", "Screenshot 2026-11-20 at 10.21.55.png",
            ])
    }

    @Test("a failure carries the folder and the cause")
    func failureCarriesTheFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let missing = folder.url.appendingPathComponent("missing", isDirectory: true)

        let result = await Self.saver(in: missing).save(Self.shot)

        guard case .failure(let failure) = result else {
            Issue.record("saving into a missing folder should fail")
            return
        }
        #expect(failure.folder.path == missing.path)
        #expect(!failure.isPermissionDenied)
        #expect(try folder.fileNames().isEmpty)
    }

    @Test("a folder the app may not write to is recognized as a permission problem")
    func permissionFailure() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: folder.url.path)

        let result = await Self.saver(in: folder.url).save(Self.shot)

        guard case .failure(let failure) = result else {
            Issue.record("saving into a read-only folder should fail")
            return
        }
        #expect(failure.isPermissionDenied)
    }

    @Test("the work is not done on the main thread")
    func offTheMainThread() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let wasOnMain = OSAllocatedUnfairLock(initialState: true)
        let saver = Self.saver(in: folder.url) {
            wasOnMain.withLock { $0 = Thread.isMainThread }
        }

        _ = try await saver.save(Self.shot).get()

        #expect(!wasOnMain.withLock { $0 })
    }
}
