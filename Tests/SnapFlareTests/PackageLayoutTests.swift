import Foundation
import Testing

/// Guards the package layout that Xcode previews depend on.
///
/// Xcode cannot preview views that live in an executable target, so all app code lives in the
/// `SnapFlare` library target and the launcher only starts it. Anything added to the launcher
/// silently loses its previews.
struct PackageLayoutTests {
    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    @Test("The launcher target holds nothing but the entry point")
    func launcherHoldsOnlyTheEntryPoint() throws {
        let launcher = packageRoot().appendingPathComponent("Sources/SnapFlareLauncher")
        let files = try FileManager.default.contentsOfDirectory(atPath: launcher.path)
        #expect(files == ["main.swift"])

        let source = try String(
            contentsOf: launcher.appendingPathComponent("main.swift"), encoding: .utf8)
        #expect(!source.contains("#Preview"))
    }
}
