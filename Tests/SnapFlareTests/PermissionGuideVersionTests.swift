import Foundation
import Testing

@testable import SnapFlare

@Suite("PermissionGuideVersion")
struct PermissionGuideVersionTests {
    /// (major, minor, drag offered, audio-only list, fallback line)
    private static let table: [(Int, Int, Bool, Bool, Bool)] = [
        (13, 6, true, false, false),
        (14, 0, true, false, false),
        (14, 8, true, false, false),
        (15, 0, true, true, false),
        (15, 6, true, true, false),
        (26, 0, true, true, false),
        (26, 6, true, true, false),
        (27, 0, true, true, false),
        (27, 1, true, true, false),
        (27, 2, true, true, false),
        (27, 3, false, true, true),
        (27, 4, false, true, true),
        (28, 0, false, true, true),
        (30, 1, false, true, true),
    ]

    @Test("what the guide offers and says, by the version of macOS")
    func decisionTable() {
        for (major, minor, drag, audioList, fallback) in Self.table {
            let version = PermissionGuideVersion(majorVersion: major, minorVersion: minor)
            #expect(version.offersDrag == drag, "macOS \(major).\(minor): drag")
            #expect(version.hasAudioOnlyList == audioList, "macOS \(major).\(minor): audio list")
            #expect(version.addsFallbackNote == fallback, "macOS \(major).\(minor): fallback")
        }
    }

    @Test("27.2 is the last version with the drag, and 27.3 the first without it")
    func dragBoundary() {
        #expect(PermissionGuideVersion(majorVersion: 27, minorVersion: 2).offersDrag)
        #expect(!PermissionGuideVersion(majorVersion: 27, minorVersion: 3).offersDrag)
        #expect(
            PermissionGuideVersion(majorVersion: 27, minorVersion: 2).addsFallbackNote
                != PermissionGuideVersion(majorVersion: 27, minorVersion: 3).addsFallbackNote)
    }

    @Test("macOS 15 is the first version with the new name and the second list")
    func audioListBoundary() {
        #expect(!PermissionGuideVersion(majorVersion: 14, minorVersion: 99).hasAudioOnlyList)
        #expect(PermissionGuideVersion(majorVersion: 15, minorVersion: 0).hasAudioOnlyList)
    }

    @Test("a patch release does not change what the guide says")
    func patchDoesNotMatter() {
        let atTheEdge = PermissionGuideVersion(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 99))
        #expect(atTheEdge.offersDrag)
        #expect(!atTheEdge.addsFallbackNote)
        let after = PermissionGuideVersion(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
        #expect(!after.offersDrag)
        #expect(after.addsFallbackNote)
    }

    @Test("the current version is the one of the system this runs on")
    func currentIsTheSystem() {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        #expect(PermissionGuideVersion.current == PermissionGuideVersion(system))
    }
}
