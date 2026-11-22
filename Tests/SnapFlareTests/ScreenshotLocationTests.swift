import Foundation
import Testing
import os

@testable import SnapFlare

/// These tests never read the real screenshot settings and never look at the real file system:
/// both lookups are replaced by closures.
@Suite("ScreenshotLocation")
struct ScreenshotLocationTests {
    private static let desktop = folder("/Users/tester/Desktop")

    private static func folder(_ path: String) -> URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }

    private static func location(
        setting: String?, custom: String? = nil, existingFolders: Set<String> = []
    ) -> ScreenshotLocation {
        ScreenshotLocation(
            preference: { setting },
            desktop: { desktop },
            isFolder: { existingFolders.contains($0.path) },
            custom: { custom }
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

    // MARK: The folder chosen in Settings

    @Test("a folder chosen in Settings wins over the system screenshot settings")
    func customFolderWins() {
        let location = Self.location(
            setting: "/Users/tester/System", custom: "/Users/tester/Mine",
            existingFolders: ["/Users/tester/System", "/Users/tester/Mine"])

        #expect(location.resolve().path == "/Users/tester/Mine")
        #expect(location.resolution() == .custom(Self.folder("/Users/tester/Mine")))
    }

    @Test("a folder chosen in Settings gets a leading tilde expanded too")
    func customFolderExpandsTheTilde() {
        let mine = "\(NSHomeDirectory())/Mine"
        let location = Self.location(setting: nil, custom: "~/Mine", existingFolders: [mine])

        #expect(location.resolve().path == mine)
    }

    @Test("with no folder chosen in Settings it follows the system screenshot settings")
    func followsTheSystem() {
        let withSetting = Self.location(
            setting: "/Users/tester/System", existingFolders: ["/Users/tester/System"])
        let withoutSetting = Self.location(setting: nil)

        #expect(withSetting.resolution() == .system(Self.folder("/Users/tester/System")))
        #expect(withoutSetting.resolution() == .system(Self.desktop))
    }

    @Test(
        "a folder chosen in Settings that cannot be used falls back to the system folder",
        arguments: [
            // Gone or not a folder (the closure knows no folders), then not an absolute path.
            "/Users/tester/Gone", "Shots", "./Shots", "",
        ])
    func customFolderUnavailable(chosen: String) {
        let system = Self.location(
            setting: "/Users/tester/System", custom: chosen,
            existingFolders: ["/Users/tester/System"])
        let desktopOnly = Self.location(setting: nil, custom: chosen)

        #expect(
            system.resolution()
                == .customUnavailable(
                    chosen: chosen, using: Self.folder("/Users/tester/System")))
        #expect(system.resolve().path == "/Users/tester/System")
        #expect(
            desktopOnly.resolution() == .customUnavailable(chosen: chosen, using: Self.desktop))
        #expect(desktopOnly.resolve() == Self.desktop)
    }

    @Test("a relative folder chosen in Settings is not used even when everything exists")
    func relativeCustomFolder() {
        let location = ScreenshotLocation(
            preference: { nil }, desktop: { Self.desktop }, isFolder: { _ in true },
            custom: { "Shots" })

        #expect(location.resolve() == Self.desktop)
    }

    @Test("asks for the folder chosen in Settings on every call, so a change applies at once")
    func readsTheCustomFolderEveryTime() {
        let custom = OSAllocatedUnfairLock<String?>(initialState: "/Users/tester/A")
        let location = ScreenshotLocation(
            preference: { nil }, desktop: { Self.desktop }, isFolder: { _ in true },
            custom: { custom.withLock { $0 } })

        #expect(location.resolve().path == "/Users/tester/A")
        custom.withLock { $0 = "/Users/tester/B" }
        #expect(location.resolve().path == "/Users/tester/B")
        custom.withLock { $0 = nil }
        #expect(location.resolve() == Self.desktop)
    }

    @Test("the real location can be built around a folder chosen in Settings")
    func liveWithACustomFolder() throws {
        // Only looks at a folder this test creates in the temporary directory.
        let temporary = try TemporaryFolder()
        defer { temporary.remove() }
        let location = ScreenshotLocation.live(customFolder: { temporary.url.path })

        #expect(location.resolve().path == temporary.url.path)
        #expect(ScreenshotLocation.live.custom() == nil)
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
