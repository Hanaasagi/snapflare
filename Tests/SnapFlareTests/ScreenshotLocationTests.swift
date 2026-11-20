import Foundation
import Testing
import os

@testable import SnapFlare

/// These tests never read the real screenshot settings and never look at the real file system:
/// both lookups are replaced by closures.
@Suite("ScreenshotLocation")
struct ScreenshotLocationTests {
    private static let desktop = URL(fileURLWithPath: "/Users/tester/Desktop", isDirectory: true)

    private static func location(
        setting: String?, existingFolders: Set<String> = []
    ) -> ScreenshotLocation {
        ScreenshotLocation(
            preference: { setting },
            desktop: { desktop },
            isFolder: { existingFolders.contains($0.path) }
        )
    }

    @Test("uses the folder chosen in the system screenshot settings")
    func usesTheConfiguredFolder() {
        let location = Self.location(
            setting: "/Users/tester/Shots", existingFolders: ["/Users/tester/Shots"])

        #expect(location.resolve().path == "/Users/tester/Shots")
    }

    @Test("expands a leading tilde to the home folder")
    func expandsTheTilde() {
        let shots = "\(NSHomeDirectory())/Shots"
        let location = Self.location(setting: "~/Shots", existingFolders: [shots])

        #expect(location.resolve().path == shots)
    }

    @Test("falls back to the Desktop when no folder is set")
    func noSetting() {
        #expect(Self.location(setting: nil).resolve() == Self.desktop)
    }

    @Test("falls back to the Desktop when the folder does not exist or is not a folder")
    func missingFolder() {
        // No folder exists as far as the closure is concerned.
        let location = Self.location(setting: "/Users/tester/Gone")

        #expect(location.resolve() == Self.desktop)
    }

    @Test(
        "falls back to the Desktop for a setting that is not an absolute path",
        arguments: ["", "Shots", "./Shots"])
    func relativeSetting(setting: String) {
        // A relative path would be resolved against whatever folder the app runs in, so it must
        // not be used even when everything "exists".
        let location = ScreenshotLocation(
            preference: { setting },
            desktop: { Self.desktop },
            isFolder: { _ in true }
        )

        #expect(location.resolve() == Self.desktop)
    }

    @Test("reads the setting again on every call, so a change in System Settings applies at once")
    func readsEveryTime() {
        let setting = OSAllocatedUnfairLock<String?>(initialState: "/Users/tester/A")
        let location = ScreenshotLocation(
            preference: { setting.withLock { $0 } },
            desktop: { Self.desktop },
            isFolder: { _ in true }
        )

        #expect(location.resolve().path == "/Users/tester/A")
        setting.withLock { $0 = "/Users/tester/B" }
        #expect(location.resolve().path == "/Users/tester/B")
        setting.withLock { $0 = nil }
        #expect(location.resolve() == Self.desktop)
    }

    @Test("the real Desktop lookup asks the system instead of using a fixed path")
    func liveDesktopComesFromTheSystem() {
        // Only computes the path; it does not touch the folder, so no permission prompt.
        let desktop = ScreenshotLocation.live.desktop()

        #expect(desktop.lastPathComponent == "Desktop")
        #expect(desktop.path.hasPrefix(NSHomeDirectory()))
    }

    @Test("the real folder check accepts a folder, and rejects a file and a path that is not there")
    func liveFolderCheck() throws {
        // Only looks at a folder and a file that this test creates in the temporary directory.
        let temporary = try TemporaryFolder()
        defer { temporary.remove() }
        let file = temporary.url.appendingPathComponent("not-a-folder.png")
        try Data([0]).write(to: file)
        let isFolder = ScreenshotLocation.live.isFolder

        #expect(isFolder(temporary.url))
        #expect(!isFolder(file))
        #expect(!isFolder(temporary.url.appendingPathComponent("missing", isDirectory: true)))
    }
}
